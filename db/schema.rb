# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_07_15_212002) do
  create_schema "extensions"

  # These are extensions that must be enabled in order to support this database
  enable_extension "extensions.pg_stat_statements"
  enable_extension "extensions.pgcrypto"
  enable_extension "extensions.uuid-ossp"
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vault.supabase_vault"

  create_table "public.games", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "blue_score"
    t.uuid "blue_team_id"
    t.date "date", null: false
    t.text "external_id"
    t.integer "game_length_seconds"
    t.uuid "patch_id"
    t.integer "red_score"
    t.uuid "red_team_id"
    t.text "series_format"
    t.integer "series_game_number"
    t.uuid "tournament_id"
    t.text "winner_side"
    t.index ["tournament_id", "date", "blue_team_id", "red_team_id"], name: "idx_games_series"
    t.check_constraint "series_format = ANY (ARRAY['Bo1'::text, 'Bo3'::text, 'Bo5'::text])", name: "games_series_format_check"
    t.check_constraint "winner_side = ANY (ARRAY['blue'::text, 'red'::text])", name: "games_winner_side_check"
    t.unique_constraint ["external_id"], name: "games_external_id_key"
  end

  create_table "public.ingest_runs", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.text "error_message"
    t.string "source_file_id", null: false
    t.datetime "source_file_modified_at", null: false
    t.datetime "started_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.string "status", default: "running", null: false
    t.jsonb "summary_json"
    t.datetime "updated_at", null: false
    t.index ["source_file_id", "source_file_modified_at"], name: "idx_on_source_file_id_source_file_modified_at_1ecc5358b9"
  end

  create_table "public.patches", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.date "release_date", null: false
    t.text "version", null: false

    t.unique_constraint ["version"], name: "patches_version_key"
  end

  create_table "public.player_game_stats", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "assists"
    t.text "champion"
    t.integer "cs_total"
    t.integer "deaths"
    t.uuid "game_id"
    t.integer "kills"
    t.uuid "player_id"
    t.text "result"
    t.text "side"
    t.uuid "team_id"
    t.index ["player_id", "game_id", "team_id"], name: "idx_player_game_stats_lookup"
    t.check_constraint "result = ANY (ARRAY['win'::text, 'loss'::text])", name: "player_game_stats_result_check"
    t.check_constraint "side = ANY (ARRAY['blue'::text, 'red'::text])", name: "player_game_stats_side_check"
    t.unique_constraint ["game_id", "player_id"], name: "player_game_stats_game_player_unique"
  end

  create_table "public.players", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "role", null: false
    t.text "summoner_name", null: false
    t.uuid "team_id"

    t.check_constraint "role = ANY (ARRAY['top'::text, 'jungle'::text, 'mid'::text, 'bot'::text, 'support'::text])", name: "players_role_check"
    t.unique_constraint ["summoner_name"], name: "players_summoner_name_unique"
  end

  create_table "public.teams", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "acronym", null: false
    t.text "name", null: false
    t.text "region", null: false

    t.unique_constraint ["name"], name: "teams_name_unique"
  end

  create_table "public.tournaments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "name", null: false
    t.text "region", null: false
    t.text "split"
    t.text "tier", null: false
    t.integer "year", null: false
    t.index ["region", "year", "split"], name: "idx_tournaments_lookup"
    t.check_constraint "tier = ANY (ARRAY['regional'::text, 'international'::text])", name: "tournaments_tier_check"
    t.unique_constraint ["region", "year", "split"], name: "tournaments_region_year_split_unique"
  end

  add_foreign_key "public.games", "public.patches", name: "games_patch_id_fkey"
  add_foreign_key "public.games", "public.teams", column: "blue_team_id", name: "games_blue_team_id_fkey"
  add_foreign_key "public.games", "public.teams", column: "red_team_id", name: "games_red_team_id_fkey"
  add_foreign_key "public.games", "public.tournaments", name: "games_tournament_id_fkey"
  add_foreign_key "public.player_game_stats", "public.games", name: "player_game_stats_game_id_fkey"
  add_foreign_key "public.player_game_stats", "public.players", name: "player_game_stats_player_id_fkey"
  add_foreign_key "public.player_game_stats", "public.teams", name: "player_game_stats_team_id_fkey"
  add_foreign_key "public.players", "public.teams", name: "players_team_id_fkey"

end
