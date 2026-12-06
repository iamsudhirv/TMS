# Sidekiq job behind every upload: inspects the file's real type, re-checks the uploader's permission, attaches it to its record
# (running the model's own validations) and records the outcome. A failed file is purged and the uploader is told why.
class AttachUploadJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  class Rejected < StandardError; end

  def perform(upload_id, organization_id)
    organization = Organization.find(organization_id)
    Tenant.with(organization) do
      upload = Upload.find(upload_id)
      return unless upload.status == "queued"

      upload.update!(status: "processing")
      begin
        process(upload)
        upload.update!(status: "done", finished_at: Time.current, error: nil)
      rescue Rejected => e
        fail_upload(upload, e.message)
      rescue StandardError => e
        Rails.logger.error("upload #{upload.id} failed: #{e.class}: #{e.message}")
        fail_upload(upload, "Something went wrong while processing the file. Please try again.")
      end
    end
  end

  private

  def process(upload)
    blob = upload.blob or raise Rejected, "The file was lost before it could be processed."
    rules = Uploads::Policy.rules_for(upload.attachment_name)
    detected = blob.open { |file| Marcel::MimeType.for(file, name: blob.filename.to_s, declared_type: blob.content_type) }
    blob.update!(content_type: detected)
    raise Rejected, "is not an allowed file type" unless rules.content_types.include?(detected)

    target = upload.target or raise Rejected, "The item it belongs to no longer exists."
    raise Rejected, "You no longer have permission to add files here." unless allowed?(upload, target)
    raise Rejected, "A task can hold at most #{Uploads::Policy::MAX_FILES_PER_TASK} files." if target.is_a?(Task) && target.files.count >= Uploads::Policy::MAX_FILES_PER_TASK

    target.public_send(upload.attachment_name).attach(blob)
    raise Rejected, target.errors.full_messages.to_sentence if target.errors.any?

    Activities::Record.call(trackable: target, action: "attachments_added", current: { file: upload.filename }, user: upload.user) if target.is_a?(Task)
  end

  def allowed?(upload, target)
    membership = Membership.active.find_by(user_id: upload.user_id)
    return false unless membership

    context = PolicyContext.new(upload.user, membership)
    case target
    when Task then TaskPolicy.new(context, target).attach?
    when Project then ProjectPolicy.new(context, target).update?
    when Organization then target.id == upload.organization_id && OrganizationPolicy.new(context, target).update?
    when User then target.id == upload.user_id
    else false
    end
  end

  def fail_upload(upload, message)
    blob = upload.blob
    attached = blob && ActiveStorage::Attachment.exists?(blob_id: blob.id)
    blob&.purge unless attached
    upload.update!(status: "failed", error: message.sub(/\A(?=[a-z])/) { "" }.then { |m| m.start_with?("is ") ? "#{upload.filename} #{m}" : m }, finished_at: Time.current)
    task = upload.target.is_a?(Task) ? upload.target : nil
    Notification.create!(recipient: upload.user, kind: "upload_failed", task: task, data: { "filename" => upload.filename, "error" => upload.error })
  end
end
