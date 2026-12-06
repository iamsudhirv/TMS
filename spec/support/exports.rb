# Exports run in the background; request specs run the job inline and download the finished file.
module ExportHelpers
  include ActiveJob::TestHelper

  def run_export(kind, **params)
    perform_enqueued_jobs { post exports_path, params: { kind: kind }.merge(params) }
    export = Tenant.unscoped { Export.order(:id).last }
    get export_path(export)
    response.body
  end
end
RSpec.configure { |c| c.include ExportHelpers, type: :request }
