# Deletes finished exports (and their files) once they expire. Scheduled daily by sidekiq-cron.
class ExportCleanupJob < ApplicationJob
  queue_as :low

  def perform
    Organization.find_each do |organization|
      Tenant.with(organization) { Export.expired.find_each(&:destroy) }
    end
  end
end
