# A big piece of work inside a project that groups tasks (Jira's "Epic"). Organizations may call it something else
# (Module, Feature, Theme…) — see Organization#epic_label; the code and database always say "epic".
class Epic < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  COLORS = TaskStatus::COLORS
  STATUSES = %w[open done].freeze

  belongs_to :project
  belongs_to :created_by, class_name: "User"
  has_many :tasks, dependent: :nullify

  validates :name, presence: true, length: { maximum: 120 }, uniqueness: { scope: :project_id, case_sensitive: false }
  validates :description, length: { maximum: 5_000 }
  validates :color, inclusion: { in: COLORS }
  validates :status, inclusion: { in: STATUSES }
  validate :due_date_not_before_start_date
  validate :project_in_same_organization

  scope :ordered, -> { order(Arel.sql("epics.status = 'done'"), :name) }
  scope :open, -> { where(status: "open") }

  def open? = status == "open"
  def done? = status == "done"

  # { total:, done:, percent: } from the epic's tasks (subtasks count as tasks).
  def progress(counts = nil)
    total, finished = counts || [ tasks.work_items.count, tasks.work_items.done.count ]
    { total: total, done: finished, percent: total.zero? ? 0 : (finished * 100.0 / total).round }
  end

  # Epic id => [total, done] in two queries, for lists.
  def self.progress_counts(epics)
    ids = epics.map(&:id)
    totals = Task.work_items.where(epic_id: ids).group(:epic_id).count
    dones = Task.work_items.done.where(epic_id: ids).group(:epic_id).count
    ids.index_with { |id| [ totals.fetch(id, 0), dones.fetch(id, 0) ] }
  end

  private

  def due_date_not_before_start_date
    errors.add(:due_date, "can't be before the start date") if start_date && due_date && due_date < start_date
  end

  def project_in_same_organization
    errors.add(:project, "belongs to a different organization") if project && project.organization_id != organization_id
  end
end
