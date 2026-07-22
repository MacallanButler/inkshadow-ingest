require 'sidekiq'
require 'sidekiq-cron'

# Configure Sidekiq Redis connection
redis_url = ENV.fetch('REDIS_URL', 'redis://localhost:6379/0')

Sidekiq.configure_server do |config|
  config.redis = { url: redis_url }
  
  # Load cron schedules on server startup
  config.on(:startup) do
    schedule_file = Rails.root.join('config', 'schedule.yml')
    if File.exist?(schedule_file)
      Sidekiq::Cron::Job.load_from_hash(YAML.load_file(schedule_file))
      Rails.logger.info "Sidekiq-cron schedules loaded from config/schedule.yml"
    else
      Rails.logger.warn "Sidekiq-cron schedule file not found at config/schedule.yml"
    end
  end
end

Sidekiq.configure_client do |config|
  config.redis = { url: redis_url }
end
