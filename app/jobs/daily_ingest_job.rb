require 'csv'
require 'fileutils'

class DailyIngestJob < ApplicationJob
  queue_as :default

  def perform
    logger.info "Starting DailyIngestJob..."
    @current_step = 'Initial Setup'
    
    # 1. Initialize Downloader
    downloader = GoogleDriveDownloader.new
    
    # 2. Get newest CSV metadata
    @current_step = 'Fetch Google Drive Metadata'
    file = downloader.get_newest_csv_metadata
    
    if file.nil?
      logger.info "No CSV files found in the shared Google Drive folder."
      return
    end

    logger.info "Found newest file: #{file.name} (ID: #{file.id}, Modified: #{file.modified_time})"

    # 3. Check if already ingested
    @current_step = 'Check Ingest Runs History'
    # Parse modified time to timestamp
    modified_time = Time.parse(file.modified_time.to_s)
    
    if IngestRun.exists?(source_file_id: file.id, source_file_modified_at: modified_time, status: 'completed')
      logger.info "File #{file.name} (ID: #{file.id}) has already been successfully ingested. Exiting early."
      return
    end

    # 4. Create IngestRun record
    ingest_run = IngestRun.create!(
      source_file_id: file.id,
      source_file_modified_at: modified_time,
      status: 'running',
      started_at: Time.current
    )

    # Temporary download location
    dest_path = Rails.root.join('tmp', "ingest_#{file.id}.csv")
    summary = {}
    unresolved_roles = []
    skipped_count = 0

    begin
      # 5. Download the CSV
      @current_step = 'Download CSV'
      logger.info "Downloading file to #{dest_path}..."
      downloader.download_file(file.id, dest_path)

      # 6. Parse and Ingest inside a Transaction
      @current_step = 'Parse CSV'
      logger.info "Parsing CSV file..."
      csv_content = File.read(dest_path, encoding: 'bom|utf-8')
      csv = CSV.parse(csv_content, headers: true)
      
      # Filter player rows (excluding team summaries)
      all_rows = csv.map(&:to_h)
      player_rows = all_rows.select { |r| r['position']&.downcase&.strip != 'team' }

      logger.info "Total CSV rows: #{all_rows.size}, Player rows: #{player_rows.size}"

      ActiveRecord::Base.transaction do
        # --- Step 1: Resolve Patches ---
        @current_step = 'Resolve Patches'
        logger.info "Loading patches from database..."
        all_patches = Patch.all.to_a
        patch_map = all_patches.each_with_object({}) { |p, h| h[p.version] = p.id }
        sorted_patches = all_patches.sort_by { |p| p.release_date.to_s }

        get_patch_id = ->(game_date, patch_version) {
          normalized = IngestNormalizer.normalize_patch(patch_version)
          # Try direct match
          return patch_map[normalized] if patch_map.key?(normalized)
          
          # Fallback to date-based lookup
          best_patch_id = nil
          formatted_date = game_date.to_s[0..9]
          sorted_patches.each do |p|
            if p.release_date.to_s <= formatted_date
              best_patch_id = p.id
            else
              break
            end
          end
          best_patch_id
        }

        # --- Step 2: Build Unique Tournaments ---
        @current_step = 'Upsert Tournaments'
        logger.info "Processing unique tournaments..."
        unique_tournaments = {}
        player_rows.each do |row|
          key = "#{row['league']&.upcase&.strip}|#{row['split'].presence || 'Unknown'}|#{row['year']}"
          next if unique_tournaments.key?(key)

          region = row['league']&.upcase&.strip
          tier = %w[WORLDS MSI].include?(region) ? 'international' : 'regional'
          
          unique_tournaments[key] = {
            name: "#{region} #{row['year']} #{row['split'].presence || 'Unknown'}",
            region: region,
            tier: tier,
            year: row['year'].to_i,
            split: row['split'].presence || 'Unknown'
          }
        end

        tournament_map = {}
        if unique_tournaments.any?
          t_results = Tournament.upsert_all(
            unique_tournaments.values,
            unique_by: [:region, :year, :split],
            returning: [:id, :region, :year, :split]
          )
          t_results.each do |t|
            key = "#{t['region']}|#{t['split'] || 'Unknown'}|#{t['year']}"
            tournament_map[key] = t['id']
          end
        end
        logger.info "Tournaments upserted: #{tournament_map.size}"

        # --- Step 3: Build Unique Teams ---
        @current_step = 'Upsert Teams'
        logger.info "Processing unique teams..."
        unique_teams = {}
        player_rows.each do |row|
          canonical_name = IngestNormalizer.resolve_alias(row['teamname'])
          next if canonical_name.blank? || unique_teams.key?(canonical_name)

          unique_teams[canonical_name] = {
            name: canonical_name,
            acronym: (row['teamname'] || '').upcase[0..4],
            region: row['league']&.upcase&.strip
          }
        end

        team_map = {}
        if unique_teams.any?
          team_results = Team.upsert_all(
            unique_teams.values,
            unique_by: :name,
            returning: [:id, :name]
          )
          team_results.each do |tm|
            team_map[tm['name']] = tm['id']
          end
        end
        logger.info "Teams upserted: #{team_map.size}"

        # --- Step 4: Build Unique Players ---
        @current_step = 'Upsert Players'
        logger.info "Processing unique players..."
        unique_players = {}
        player_rows.each do |row|
          canonical_player = IngestNormalizer.resolve_alias(row['playername'])
          next if canonical_player.blank? || unique_players.key?(canonical_player)

          role = IngestNormalizer.normalize_role(row['position'])
          if role.nil?
            unresolved_roles << "#{row['playername']} (#{row['position']})"
            next
          end

          canonical_team = IngestNormalizer.resolve_alias(row['teamname'])
          team_id = team_map[canonical_team]
          next if team_id.nil? # Skip if team doesn't exist

          unique_players[canonical_player] = {
            summoner_name: canonical_player,
            role: role,
            team_id: team_id
          }
        end

        player_map = {}
        if unique_players.any?
          player_results = Player.upsert_all(
            unique_players.values,
            unique_by: :summoner_name,
            returning: [:id, :summoner_name]
          )
          player_results.each do |p|
            player_map[p['summoner_name']] = p['id']
          end
        end
        logger.info "Players upserted: #{player_map.size}"

        # --- Step 5: Build Games ---
        @current_step = 'Upsert Games'
        logger.info "Processing unique games..."
        
        # Group player rows by gameid
        games_grouped = player_rows.select { |r| r['gameid'].present? }.group_by { |r| r['gameid'] }
        unique_games = {}

        games_grouped.each do |game_id, rows_for_game|
          next if unique_games.key?(game_id)

          first_row = rows_for_game.first
          tournament_key = "#{first_row['league']&.upcase&.strip}|#{first_row['split'].presence || 'Unknown'}|#{first_row['year']}"
          tournament_id = tournament_map[tournament_key]
          patch_id = get_patch_id.call(first_row['date'], first_row['patch'])
          
          next if tournament_id.nil? || patch_id.nil?

          # Identify blue and red team IDs
          blue_row = rows_for_game.find { |r| r['side']&.downcase&.strip == 'blue' }
          red_row = rows_for_game.find { |r| r['side']&.downcase&.strip == 'red' }
          
          blue_team_id = blue_row ? team_map[IngestNormalizer.resolve_alias(blue_row['teamname'])] : nil
          red_team_id = red_row ? team_map[IngestNormalizer.resolve_alias(red_row['teamname'])] : nil
          
          next if blue_team_id.nil? || red_team_id.nil?

          # Result logic: result = '1' on side means that side won
          side = first_row['side']&.downcase&.strip
          is_blue = (side == 'blue')
          winner_side = first_row['result'] == '1' ? side : (is_blue ? 'red' : 'blue')

          unique_games[game_id] = {
            tournament_id: tournament_id,
            patch_id: patch_id,
            date: first_row['date'].to_s[0..9],
            winner_side: winner_side,
            game_length_seconds: (first_row['gamelength'].to_f * 60).round,
            series_format: first_row['bestof'].present? ? "Bo#{first_row['bestof']}" : 'Bo1',
            series_game_number: first_row['game'].to_i,
            external_id: game_id,
            blue_team_id: blue_team_id,
            red_team_id: red_team_id
          }
        end

        game_map = {}
        if unique_games.any?
          game_results = Game.upsert_all(
            unique_games.values,
            unique_by: :external_id,
            returning: [:id, :external_id]
          )
          game_results.each do |g|
            game_map[g['external_id']] = g['id']
          end
        end
        logger.info "Games upserted: #{game_map.size}"

        # --- Step 6: Build PlayerGameStats ---
        @current_step = 'Upsert Player Game Stats'
        logger.info "Processing player game stats..."
        stat_rows = []

        player_rows.each do |row|
          game_id = game_map[row['gameid']]
          player_id = player_map[IngestNormalizer.resolve_alias(row['playername'])]
          team_id = team_map[IngestNormalizer.resolve_alias(row['teamname'])]

          if game_id.nil? || player_id.nil? || team_id.nil?
            skipped_count += 1
            next
          end

          cs_total = row['total cs'].presence || row['minionkills'].presence || '0'

          stat_rows << {
            game_id: game_id,
            player_id: player_id,
            team_id: team_id,
            side: row['side']&.downcase&.strip,
            champion: row['champion'],
            kills: row['kills'].to_i,
            deaths: row['deaths'].to_i,
            assists: row['assists'].to_i,
            cs_total: cs_total.to_i,
            result: row['result'] == '1' ? 'win' : 'loss'
          }
        end

        # Batch upsert in slices of 500
        stat_rows.each_slice(500) do |slice|
          PlayerGameStat.upsert_all(slice, unique_by: [:game_id, :player_id])
        end

        logger.info "PlayerGameStats upserted: #{stat_rows.size} (skipped: #{skipped_count})"

        summary = {
          tournaments_count: tournament_map.size,
          teams_count: team_map.size,
          players_count: player_map.size,
          games_count: game_map.size,
          stat_rows_count: stat_rows.size,
          skipped_rows_count: skipped_count,
          unresolved_roles_count: unresolved_roles.uniq.size
        }
      end

      # 7. Update IngestRun on Success
      @current_step = 'Finalize Success'
      ingest_run.update!(
        status: 'completed',
        completed_at: Time.current,
        summary_json: summary
      )
      logger.info "Ingestion completed successfully: #{summary.inspect}"

    rescue => e
      logger.error "Ingestion failed during step '#{@current_step}': #{e.message}"
      logger.error e.backtrace.join("\n")

      # 8. Update IngestRun on Failure
      if ingest_run
        ingest_run.update!(
          status: 'failed',
          completed_at: Time.current,
          error_message: "Step: #{@current_step}. Error: #{e.message}"
        )
      end

      # 9. Send alert email
      begin
        FailureNotificationMailer.alert_email(
          error_message: e.message,
          step: @current_step,
          file_id: file&.id,
          file_name: file&.name
        ).deliver_now
        logger.info "Failure alert email sent."
      rescue => mail_err
        logger.error "Failed to send alert email: #{mail_err.message}"
      end

      # Re-raise error to let queue runner handle retry/tracking
      raise e
    ensure
      # Cleanup temp file
      if File.exist?(dest_path)
        begin
          File.delete(dest_path)
          logger.info "Cleaned up temp file: #{dest_path}"
        rescue => cleanup_err
          logger.error "Failed to delete temp file: #{cleanup_err.message}"
        end
      end
    end
  end
end
