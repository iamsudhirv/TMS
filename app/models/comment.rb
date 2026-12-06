class Comment < ApplicationRecord
  include Tenant::Scoped

  belongs_to :task
  belongs_to :user
  belongs_to :parent, class_name: "Comment", optional: true
  has_many :replies, class_name: "Comment", foreign_key: :parent_id, inverse_of: :parent, dependent: :destroy
  has_many :comment_mentions, dependent: :destroy
  has_many :mentioned_users, through: :comment_mentions, source: :user

  validates :body, presence: true, length: { maximum: 10_000 }
  validate :parent_is_top_level_on_same_task

  after_create :sync_mentions_and_watchers
  after_update :sync_mentions, if: :saved_change_to_body?
  after_create_commit :notify

  scope :top_level, -> { where(parent_id: nil) }
  scope :recent, -> { order(created_at: :desc, id: :desc) }
  scope :chronological, -> { order(:created_at, :id) }

  def edited? = edited_at.present?

  private

  def notify
    mentioned = mentioned_users.to_a
    excerpt = body.truncate(160)
    Notifications::Dispatch.call(kind: "mentioned", task: task, recipients: mentioned, actor: user, data: { excerpt: excerpt })
    Notifications::Dispatch.call(kind: "comment_added", task: task, recipients: task.watchers.to_a - mentioned, actor: user, data: { excerpt: excerpt })
  end

  def parent_is_top_level_on_same_task
    return unless parent

    errors.add(:parent, "must be a comment on the same task") if parent.task_id != task_id
    errors.add(:parent, "can't be a reply itself") if parent.parent_id.present?
  end

  def sync_mentions_and_watchers
    sync_mentions
    task.watch!(user)
  end

  def sync_mentions
    Comments::Mentions.sync(self)
  end
end
