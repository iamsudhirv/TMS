class ExportsController < ApplicationController
  def index
    authorize Export
    @pagy, @exports = pagy(:offset, policy_scope(Export).recent, limit: 20)
    @active = policy_scope(Export).where(status: %w[queued processing]).exists?
  end

  # Queues the export on Sidekiq; the person is notified when the file is ready.
  def create
    export = Export.new(user: current_user, kind: params[:kind].to_s, params: Export.clean_params(params.permit(*Export::PARAM_KEYS)))
    authorize export, :create?
    policy_scope(Project).find(export.params["project_id"]) if export.params["project_id"].present? # unknown/hidden project → 404
    if export.save
      ExportJob.perform_later(export.id, current_organization.id)
      redirect_to exports_path, notice: "Export queued. It will appear here (and in your notifications) when it's ready."
    else
      redirect_back_or_to exports_path, alert: export.errors.full_messages.to_sentence
    end
  end

  def show
    export = policy_scope(Export).find(params[:id])
    authorize export
    return redirect_to(exports_path, alert: "This export isn't ready yet.") unless export.ready? && export.file.attached?

    send_data export.file.download, filename: export.filename, type: "text/csv", disposition: "attachment"
  end

  def destroy
    export = policy_scope(Export).find(params[:id])
    authorize export
    export.destroy!
    redirect_to exports_path, notice: "Export deleted."
  end
end
