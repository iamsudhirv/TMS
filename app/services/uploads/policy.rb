module Uploads
  # What each upload target accepts. One place for sizes, extensions and content types.
  module Policy
    IMAGE_TYPES = %w[image/png image/jpeg image/webp].freeze
    IMAGE_EXTENSIONS = %w[png jpg jpeg webp].freeze
    FILE_TYPES = %w[
      image/png image/jpeg image/gif image/webp application/pdf text/plain text/csv text/markdown application/zip application/json
      application/msword application/vnd.ms-excel application/vnd.ms-powerpoint
      application/vnd.openxmlformats-officedocument.wordprocessingml.document
      application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
      application/vnd.openxmlformats-officedocument.presentationml.presentation
    ].freeze
    FILE_EXTENSIONS = %w[png jpg jpeg gif webp pdf txt csv md zip json doc docx xls xlsx ppt pptx].freeze

    Rules = Struct.new(:max_size, :extensions, :content_types, :max_per_request, keyword_init: true)

    FILES = Rules.new(max_size: 25.megabytes, extensions: FILE_EXTENSIONS, content_types: FILE_TYPES, max_per_request: 10)
    IMAGE = Rules.new(max_size: 2.megabytes, extensions: IMAGE_EXTENSIONS, content_types: IMAGE_TYPES, max_per_request: 1)
    MAX_FILES_PER_TASK = 50
    MAX_PENDING_PER_USER = 30

    def self.rules_for(attachment_name) = attachment_name == "files" ? FILES : IMAGE
  end
end
