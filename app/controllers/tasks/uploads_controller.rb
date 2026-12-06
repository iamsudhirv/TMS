module Tasks
  # The caller's own in-flight and failed uploads for a task (polled by a Turbo Frame on the task page).
  class UploadsController < BaseController
    before_action :set_task

    def index
      authorize @task, :show?
      @uploads = own_uploads.where(status: %w[queued processing failed]).recent.limit(20)
      render layout: false
    end

    # Dismisses a failed upload row.
    def destroy
      authorize @task, :show?
      own_uploads.failed.find(params[:id]).destroy
      redirect_to task_path(@task, anchor: "attachments")
    end

    private

    def own_uploads = Upload.for_target(@task).where(user_id: current_user.id, attachment_name: "files")

    def set_task = super(params[:task_id] || Upload.find(params[:id]).target_id)
  end
end
