namespace :tasku do
  desc "Queue due-soon and overdue reminders (schedule daily with cron / Kamal / a Sidekiq scheduler)"
  task due_reminders: :environment do
    DueRemindersJob.perform_later
  end
end
