class TimeEntry < ApplicationRecord
  include Tenant::Scoped

  SOURCES = %w[manual timer].freeze
  PHASES = %w[dev qa verify].freeze
  MAX_MINUTES = 24 * 60

  belongs_to :task
  belongs_to :project
  belongs_to :user

  validates :started_at, presence: true
  validates :source, inclusion: { in: SOURCES }
  validates :phase, inclusion: { in: PHASES }
  validates :note, length: { maximum: 500 }
  validates :minutes, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_MINUTES }, unless: :running?
  validate :user_is_active_organization_member
  validate :task_in_same_organization

  before_validation { self.project_id = task&.project_id }

  scope :finished, -> { where.not(ended_at: nil) }
  scope :running, -> { where(ended_at: nil) }
  scope :dev, -> { where(phase: "dev") }
  scope :qa, -> { where(phase: "qa") }
  scope :verify, -> { where(phase: "verify") }
  scope :recent, -> { order(started_at: :desc, id: :desc) }
  scope :between, ->(from, to) { where(started_at: from...to) }

  def running? = ended_at.nil?

  def elapsed_minutes = running? ? ((Time.current - started_at) / 60).floor : minutes

  def stop!(at = Time.current)
    update!(ended_at: at, minutes: [ ((at - started_at) / 60.0).round, 1 ].max.clamp(1, MAX_MINUTES))
  end

  private

  def user_is_active_organization_member
    return if user_id.blank? || organization_id.blank?

    errors.add(:user, "must be an active member of the organization") unless Membership.active.exists?(user_id: user_id, organization_id: organization_id)
  end

  def task_in_same_organization
    errors.add(:task, "belongs to a different organization") if task && task.organization_id != organization_id
  end
end
