class ActivityLog < ApplicationRecord
  include Tenant::Scoped

  belongs_to :user, optional: true
  belongs_to :trackable, polymorphic: true

  validates :action, presence: true

  # Loads users and the records each log is about (with tasks' projects) without N+1 queries; returns an array.
  def self.with_targets(relation)
    logs = relation.includes(user: :avatar_attachment).to_a
    ActiveRecord::Associations::Preloader.new(records: logs, associations: :trackable).call
    tasks = logs.filter_map { |log| log.trackable if log.trackable.is_a?(Task) }.uniq
    ActiveRecord::Associations::Preloader.new(records: tasks, associations: :project).call if tasks.any?
    logs
  end

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  before_update { raise ActiveRecord::ReadOnlyRecord, "activity logs are immutable" }

  def readonly? = persisted?
end
