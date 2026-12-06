module Tasks
  class AttachmentsController < BaseController
    INLINE_TYPES = %w[image/png image/jpeg image/gif image/webp application/pdf].freeze

    include StagesUploads

    before_action :set_task, only: :create
    before_action :set_attachment, only: %i[show destroy]

    def create
      authorize @task, :attach?
      result = stage_upload(@task, "files", params.dig(:task, :files))
      flash_type = result.errors.any? ? :alert : :notice
      message = result.errors.any? ? result.errors.to_sentence : upload_queued_message(result)
      redirect_to task_path(@task, anchor: "attachments"), flash_type => message
    end

    # Files are streamed through the app so the policy check runs on every download.
    def show
      authorize @task, :show?
      blob = @attachment.blob
      disposition = params[:inline] == "1" && blob.content_type.in?(INLINE_TYPES) ? "inline" : "attachment"
      send_data blob.download, filename: blob.filename.to_s, type: blob.content_type, disposition: disposition
    end

    def destroy
      authorize @task, :remove_attachment?
      name = @attachment.filename.to_s
      @attachment.purge
      Activities::Record.call(trackable: @task, action: "attachment_removed", previous: { file: name })
      redirect_to task_path(@task, anchor: "attachments"), notice: "#{name} removed."
    end

    private

    # Active Storage attachments are not tenant scoped, so ownership is proven through the task.
    def set_attachment
      attachment = ActiveStorage::Attachment.find_by!(id: params[:id], record_type: "Task", name: "files")
      set_task(attachment.record_id)
      @attachment = @task.files.find(attachment.id)
    end
  end
end
