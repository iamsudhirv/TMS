# Generates an Export's CSV in the background (Sidekiq), attaches it and tells the person it is ready.
class ExportJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(export_id, organization_id)
    organization = Organization.find(organization_id)
    Tenant.with(organization) do
      export = Export.find(export_id)
      return unless export.status == "queued"

      export.update!(status: "processing", started_at: Time.current)
      begin
        result = Exports::Generate.call(export)
        export.file.attach(io: StringIO.new(result.csv), filename: result.filename, content_type: "text/csv")
        export.update!(status: "ready", filename: result.filename, row_count: result.rows, finished_at: Time.current, expires_at: Time.current + organization.retention_days.days)
        notify(export, "export_ready")
      rescue StandardError => e
        Rails.logger.error("export #{export.id} failed: #{e.class}: #{e.message}")
        export.update!(status: "failed", error: user_message(e), finished_at: Time.current, expires_at: Time.current + Export::RETENTION)
        notify(export, "export_failed")
      end
    end
  end

  private

  def user_message(error)
    error.is_a?(Pundit::NotAuthorizedError) ? "You no longer have permission to export this data." : "Something went wrong while building the file. Please try again."
  end

  def notify(export, kind)
    Notification.create!(recipient: export.user, kind: kind, data: { "export_id" => export.id, "title" => export.title, "filename" => export.filename })
  end
end
