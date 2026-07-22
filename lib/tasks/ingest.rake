namespace :ingest do
  desc "Manually run the daily match data ingestion job (synchronous)"
  task run: :environment do
    puts "[Ingest Rake Task] Starting DailyIngestJob manually..."
    begin
      DailyIngestJob.perform_now
      puts "[Ingest Rake Task] DailyIngestJob completed successfully!"
    rescue => e
      puts "[Ingest Rake Task] ERROR: DailyIngestJob failed: #{e.message}"
      exit 1
    end
  end
end
