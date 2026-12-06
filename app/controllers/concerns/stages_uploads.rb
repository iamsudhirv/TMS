# Controllers hand uploaded files to Sidekiq instead of attaching them in the request.
module StagesUploads
  extend ActiveSupport::Concern

  private

  # Stores the file and queues AttachUploadJob. Returns the Uploads::Stage::Result.
  def stage_upload(target, attachment, files)
    Uploads::Stage.call(user: current_user, target: target, attachment: attachment, files: files)
  end

  def upload_queued_message(result, noun = "file")
    "#{result.staged} #{noun}#{'s' if result.staged != 1} received — processing in the background."
  end
end
