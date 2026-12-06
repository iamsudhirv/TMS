# A time-boxed iteration of a project. Tasks belong to at most one sprint (none = the backlog); a project runs one active sprint at a time.
class Sprint < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  STATES = %w[planned active completed].freeze

  belongs_to :project
  belongs_to :created_by, class_name: "User"
  has_many :tasks, dependent: :nullify

  validates :name, presence: true, length: { maximum: 80 }, uniqueness: { scope: :project_id, case_sensitive: false }
  validates :goal, length: { maximum: 2_000 }
  validates :start_date, :end_date, presence: true
  validates :state, inclusion: { in: STATES }
  validate :end_not_before_start
  validate :only_one_active_per_project
  validate :project_in_same_organization

  scope :recent_first, -> { order(Arel.sql("CASE state WHEN 'active' THEN 0 WHEN 'planned' THEN 1 ELSE 2 END"), start_date: :desc, id: :desc) }
  scope :open, -> { where(state: %w[planned active]) }
  scope :active, -> { where(state: "active") }

  def planned? = state == "planned"
  def active? = state == "active"
  def completed? = state == "completed"

  def days = (end_date - start_date).to_i + 1

  def days_left(today = Date.current) = active? ? [ (end_date - today).to_i, 0 ].max : nil

  def overdue?(today = Date.current) = active? && end_date < today

  # { total:, done:, percent: } over the work inside the sprint (a story that has tasks is only a container).
  def progress
    work = tasks.work_items
    total = work.count
    finished = work.done.count
    { total: total, done: finished, percent: total.zero? ? 0 : (finished * 100.0 / total).round }
  end

  def to_s = name

  private

  def end_not_before_start
    errors.add(:end_date, "can't be before the start date") if start_date && end_date && end_date < start_date
  end

  def only_one_active_per_project
    return unless active? && project_id

    clash = Sprint.unscoped.where(organization_id: organization_id, project_id: project_id, state: "active").where.not(id: id).exists?
    errors.add(:state, "— this project already has an active sprint") if clash
  end

  def project_in_same_organization
    errors.add(:project, "belongs to a different organization") if project && project.organization_id != organization_id
  end
end
