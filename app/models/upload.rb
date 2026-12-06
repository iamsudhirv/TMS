# One file on its way into a record. The web request stores the bytes (as a blob) and creates this row;
# AttachUploadJob (Sidekiq) then checks the real content and permissions and attaches it — or fails it with a reason.
class Upload < ApplicationRecord
  include Tenant::Scoped

  STATUSES = %w[queued processing done failed].freeze
  # What a person may upload into: model → attachment names.
  TARGETS = { "Task" => %w[files], "User" => %w[avatar], "Organization" => %w[logo], "Project" => %w[logo] }.freeze
  STALE_AFTER = 1.day

  belongs_to :user
  belongs_to :blob, class_name: "ActiveStorage::Blob", optional: true

  validates :status, inclusion: { in: STATUSES }
  validates :filename, presence: true
  validates :target_type, inclusion: { in: TARGETS.keys }
  validate :attachment_belongs_to_target

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  scope :pending, -> { where(status: %w[queued processing]) }
  scope :failed, -> { where(status: "failed") }
  scope :for_target, ->(record) { where(target_type: record.class.name, target_id: record.id) }

  def active? = status.in?(%w[queued processing])
  def failed? = status == "failed"
  def done? = status == "done"

  # The record being uploaded into, loaded through its normal scope (so another organization's record is simply not found).
  def target
    return nil unless TARGETS.key?(target_type)

    @target ||= case target_type
    when "Organization" then organization
    when "User" then User.find_by(id: target_id)
    else target_type.constantize.find_by(id: target_id)
    end
  end

  private

  def attachment_belongs_to_target
    errors.add(:attachment_name, "is not valid for #{target_type}") unless TARGETS.fetch(target_type, []).include?(attachment_name)
  end
end
