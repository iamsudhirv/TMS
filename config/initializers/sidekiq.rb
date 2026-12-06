redis_config = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }

Sidekiq.configure_server { |config| config.redis = redis_config }
Sidekiq.configure_client { |config| config.redis = redis_config }

# Recurring jobs (run by the Sidekiq process; one schedule for the whole cluster).
Sidekiq.configure_server do |config|
  config.on(:startup) do
    Sidekiq::Cron::Job.load_from_hash(
      "due_reminders" => { "cron" => "0 7 * * *", "class" => "DueRemindersJob", "queue" => "low", "description" => "Due-soon and overdue task reminders" },
      "upload_cleanup" => { "cron" => "45 3 * * *", "class" => "UploadCleanupJob", "queue" => "low", "description" => "Tidy finished and stuck uploads" },
      "export_cleanup" => { "cron" => "30 3 * * *", "class" => "ExportCleanupJob", "queue" => "low", "description" => "Delete expired CSV exports" }
    )
  end
end
