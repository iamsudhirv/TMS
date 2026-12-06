module Uploads
  # Receives uploaded files in the web request: quick checks (count, size, extension), stores the bytes as blobs and queues one
  # AttachUploadJob per file. Sniffing the real content, re-checking permissions and attaching all happen in the job.
  class Stage
    Result = Struct.new(:staged, :errors, keyword_init: true) { def any? = staged.positive? }

    def self.call(...) = new(...).call

    def initialize(user:, target:, attachment:, files:)
      @user = user
      @target = target
      @attachment = attachment.to_s
      @rules = Policy.rules_for(@attachment)
      @files = Array(files).select { |f| f.respond_to?(:original_filename) && f.respond_to?(:tempfile) }
    end

    def call
      return Result.new(staged: 0, errors: [ "Choose at least one file." ]) if @files.empty?
      return Result.new(staged: 0, errors: [ "You can upload at most #{@rules.max_per_request} file#{'s' if @rules.max_per_request > 1} at a time." ]) if @files.size > @rules.max_per_request
      return Result.new(staged: 0, errors: [ "You already have #{Policy::MAX_PENDING_PER_USER} uploads in progress. Wait for them to finish." ]) if Upload.pending.where(user_id: @user.id).count + @files.size > Policy::MAX_PENDING_PER_USER

      errors = []
      accepted = @files.select { |file| (problem = problem_with(file)) ? (errors << "#{file.original_filename}: #{problem}"; false) : true }
      return Result.new(staged: 0, errors: errors) if accepted.empty?
      return Result.new(staged: 0, errors: errors + [ "A task can hold at most #{Policy::MAX_FILES_PER_TASK} files." ]) if over_task_limit?(accepted.size)

      accepted.each { |file| stage(file) }
      Result.new(staged: accepted.size, errors: errors)
    end

    private

    def problem_with(file)
      return "is empty" if file.size.zero?
      return "is larger than #{@rules.max_size / 1.megabyte} MB" if file.size > @rules.max_size

      extension = File.extname(file.original_filename).delete_prefix(".").downcase
      "is not an allowed file type" unless @rules.extensions.include?(extension)
    end

    def over_task_limit?(adding)
      @target.is_a?(Task) && @target.files.count + Upload.pending.for_target(@target).count + adding > Policy::MAX_FILES_PER_TASK
    end

    def stage(file)
      name = File.basename(file.original_filename.to_s).gsub(/[^\w .\-()\[\]]/, "_").truncate(200, omission: "")
      blob = ActiveStorage::Blob.create_and_upload!(io: file.tempfile, filename: name, content_type: file.content_type.presence || "application/octet-stream", identify: false)
      upload = Upload.create!(user: @user, target_type: @target.class.name, target_id: @target.id, attachment_name: @attachment, blob: blob, filename: name, byte_size: blob.byte_size)
      AttachUploadJob.perform_later(upload.id, upload.organization_id)
    end
  end
end
