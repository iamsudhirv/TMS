# Daily tidy-up: forget finished upload records, and fail uploads that got stuck so their staged files don't pile up.
class UploadCleanupJob < ApplicationJob
  queue_as :low

  def perform
    Organization.find_each do |organization|
      Tenant.with(organization) do
        Upload.where(status: %w[queued processing]).where(created_at: ..Upload::STALE_AFTER.ago).find_each do |upload|
          upload.blob&.purge
          upload.update!(status: "failed", error: "Processing timed out.", finished_at: Time.current)
        end
        Upload.where(status: %w[done failed]).where(finished_at: ..2.days.ago).delete_all
      end
    end
  end
end
