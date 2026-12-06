class Notification < ApplicationRecord
  include Tenant::Scoped

  KINDS = %w[task_assigned comment_added mentioned status_changed due_soon overdue export_ready export_failed upload_failed].freeze
  # Which email preference (User#preferences) controls each kind.
  EMAIL_PREFERENCE = { "task_assigned" => "email_task_assigned", "comment_added" => "email_comments", "mentioned" => "email_mentions",
                       "status_changed" => "email_status_changes", "due_soon" => "email_deadlines", "overdue" => "email_deadlines" }.freeze # export_* are in-app only

  belongs_to :recipient, class_name: "User"
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :task, optional: true

  validates :kind, inclusion: { in: KINDS }

  after_create_commit :broadcast_bell

  scope :unread, -> { where(read_at: nil) }
  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def unread? = read_at.nil?

  def read! = (update!(read_at: Time.current) if unread?)

  def email_enabled?
    key = EMAIL_PREFERENCE[kind]
    key.present? && recipient.preference(key, true)
  end

  private

  # Live-updates the bell for the recipient's open tabs. Never lets a cable problem break the write.
  def broadcast_bell
    Turbo::StreamsChannel.broadcast_replace_to(
      recipient, :notifications, target: "notification_bell", partial: "notifications/bell", locals: { user: recipient }
    )
  rescue StandardError => e
    Rails.logger.warn("notification broadcast failed: #{e.class}: #{e.message}")
  end
end
