class Task < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  TYPES = %w[task bug feature improvement story].freeze
  PRIORITIES = %w[critical high medium low].freeze
  MAX_DEPTH = 3

  belongs_to :project
  belongs_to :parent, class_name: "Task", optional: true
  belongs_to :reporter, class_name: "User"
  belongs_to :task_status
  belongs_to :task_category, optional: true
  belongs_to :epic, optional: true
  belongs_to :sprint, optional: true
  belongs_to :qa_assignee, class_name: "User", optional: true

  has_many :subtasks, class_name: "Task", foreign_key: :parent_id, inverse_of: :parent, dependent: :destroy
  has_many :task_assignees, dependent: :destroy
  # validate: false — assigning existing people/labels must not re-validate them (the join records are still validated).
  has_many :assignees, through: :task_assignees, source: :user, validate: false
  has_many :task_labels, dependent: :destroy
  has_many :labels, through: :task_labels, validate: false
  has_many :task_dependencies, dependent: :destroy
  has_many :blockers, through: :task_dependencies, source: :depends_on
  has_many :dependent_links, class_name: "TaskDependency", foreign_key: :depends_on_id, inverse_of: :depends_on, dependent: :destroy
  has_many :blocked_tasks, through: :dependent_links, source: :task
  has_many :task_watchers, dependent: :destroy
  has_many :watchers, through: :task_watchers, source: :user
  has_many :comments, dependent: :destroy
  has_many :notifications, dependent: :delete_all
  has_many :time_entries, dependent: :destroy
  has_many :pull_requests, dependent: :destroy

  has_many_attached :files

  validates :title, presence: true, length: { maximum: 255 }
  validates :task_type, inclusion: { in: TYPES }
  validates :priority, inclusion: { in: PRIORITIES }
  validates :hours_required, :qa_hours_required, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 10_000 }, allow_nil: true
  validates :qa_result, inclusion: { in: %w[approved rejected] }, allow_nil: true
  validate :qa_assignee_is_active_member
  validate :due_date_not_before_start_date
  validate :reporter_is_active_organization_member
  validate :associations_in_same_organization
  validate :parent_is_valid
  validate :story_is_top_level
  validate :not_completed_while_blocked
  # Organization rules for tasks created through the form (settings: require due date / hours required).
  validates :due_date, presence: { message: "is required by your organization's settings" }, on: :task_form, if: -> { organization&.require_due_date? }
  validates :hours_required, presence: { message: "is required by your organization's settings" }, on: :task_form, if: -> { organization&.require_hours_required? }

  validate :parent_key_resolved

  before_validation :apply_parent_key
  before_validation :inherit_epic_from_parent
  before_validation :inherit_sprint_from_parent
  before_validation :assign_number, on: :create
  before_validation :default_status, on: :create
  before_save :track_completion
  after_create :watch_by_reporter
  after_update_commit :notify_status_change, if: :saved_change_to_task_status_id?
  after_save :cascade_epic_to_descendants, if: :saved_change_to_epic_id?
  after_save :cascade_sprint_to_descendants, if: :saved_change_to_sprint_id?
  after_commit :refresh_project_progress

  scope :ordered, -> { order(:position, :id) }
  # Work that actually gets done: a story that has tasks under it is only a container for them.
  scope :work_items, -> { where.not("tasks.task_type = 'story' AND EXISTS (SELECT 1 FROM tasks children WHERE children.parent_id = tasks.id)") }
  scope :stories, -> { where(task_type: "story") }
  scope :top_level, -> { where(parent_id: nil) }
  scope :done, -> { joins(:task_status).where(task_statuses: { category: "done" }) }
  scope :open, -> { joins(:task_status).where.not(task_statuses: { category: "done" }) }
  scope :overdue, -> { open.where("tasks.due_date < ?", Date.current) }

  # Lets forms refer to the parent by its key ("WEB-12" or just "12") instead of a database id.
  def parent_key = @parent_key.nil? ? parent&.key : @parent_key

  def parent_key=(value)
    @parent_key = value.to_s.strip
  end

  # Is the ticket with QA right now (handed over, not yet approved or sent back)?
  def in_qa? = qa_assignee_id.present? && qa_result.nil?

  # QA approved it and the reporter has yet to check it.
  def awaiting_verification? = verification_requested_at.present? && !done?

  # Where the ticket is in its life: development → QA → the reporter's verification → closed.
  def stage
    return "closed" if done?
    return "verify" if awaiting_verification?

    in_qa? ? "qa" : "dev"
  end

  # Who holds the ticket right now: the developers, then the QA member, then the reporter.
  def current_owners
    case stage
    when "qa" then [ qa_assignee ].compact
    when "verify" then [ reporter ]
    when "dev" then assignees.to_a
    else []
    end
  end

  # The effort phase a person's time on this ticket counts toward at the moment.
  def phase_for(user)
    return "verify" if stage == "verify" && user.id == reporter_id
    return "qa" if stage == "qa" && user.id == qa_assignee_id

    "dev"
  end

  def key = "#{project.code}-#{number}"

  def done? = task_status&.done?

  def overdue? = due_date.present? && due_date < Date.current && !done?

  # Number of levels from the root down to this task; safe against accidental loops.
  def depth
    levels = 1
    node = parent
    seen = Set.new([ id ].compact)
    while node && seen.add?(node.id)
      levels += 1
      node = node.parent
    end
    levels
  end

  def blocked?
    blockers.joins(:task_status).where.not(task_statuses: { category: "done" }).exists?
  end

  def unfinished_blockers = blockers.open

  # 0–100. A leaf is all-or-nothing; a parent is the share of its descendants that are done
  # (two cheap queries however many subtasks there are).
  def progress
    return (done? ? 100 : 0) if subtasks.empty?

    ids = descendant_ids
    (Task.where(id: ids).done.count * 100.0 / ids.size).round
  end

  def descendant_ids
    ids = []
    frontier = [ id ]
    while frontier.any?
      frontier = Task.where(parent_id: frontier).pluck(:id) - ids
      ids.concat(frontier)
    end
    ids
  end

  def logged_minutes = time_entries.finished.sum(:minutes)

  def watching?(user) = task_watchers.exists?(user_id: user.id)

  def watch!(user)
    task_watchers.find_or_create_by!(user_id: user.id)
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  def unwatch!(user) = task_watchers.where(user_id: user.id).destroy_all

  private

  def apply_parent_key
    return if @parent_key.nil?

    @parent_key_problem = nil
    return self.parent = nil if @parent_key.blank?

    prefix, number = @parent_key.upcase.match(/\A(?:([A-Z][A-Z0-9]*)-)?(\d+)\z/)&.captures
    found = number && project && (prefix.nil? || prefix == project.code) && Task.find_by(project_id: project_id, number: number.to_i)
    found ? self.parent = found : @parent_key_problem = "task #{@parent_key} was not found in this project"
  end

  def parent_key_resolved
    errors.add(:parent, @parent_key_problem) if @parent_key_problem
  end

  def assign_number
    return if number.present? || project.nil?

    self.number = project.next_task_number!
    self.position = (Task.where(project_id: project_id).maximum(:position) || 0) + 1 if position.to_i.zero?
  end

  def default_status
    return if task_status_id.present?

    TaskStatus.ensure_defaults!
    self.task_status = TaskStatus.default
  end

  def track_completion
    self.completed_at = done? ? (completed_at || Time.current) : nil
  end

  def watch_by_reporter = watch!(reporter)

  def notify_status_change
    Notifications::Dispatch.call(kind: "status_changed", task: self, recipients: watchers.to_a, data: { to: task_status.name })
  end

  # A story is the level between an epic and its tasks, so it can't sit under another task.
  def qa_assignee_is_active_member
    return unless qa_assignee_id && qa_assignee_id_changed?

    errors.add(:qa_assignee, "must be an active member of the organization") unless Membership.active.exists?(user_id: qa_assignee_id, organization_id: organization_id)
    errors.add(:qa_assignee, "must be a member of this project") if project && !project.project_memberships.exists?(user_id: qa_assignee_id)
  end

  def story_is_top_level
    errors.add(:task_type, "story can't be a subtask — make it a top-level item") if task_type == "story" && (parent_id || parent)
  end

  # Tasks under a parent always belong to the parent's epic.
  def inherit_epic_from_parent
    self.epic_id = parent.epic_id if parent
  end

  # Subtasks always travel with their parent's sprint, like its epic.
  def inherit_sprint_from_parent
    self.sprint_id = parent.sprint_id if parent
  end

  def cascade_sprint_to_descendants
    ids = descendant_ids
    Task.where(id: ids).update_all(sprint_id: sprint_id, updated_at: Time.current) if ids.any?
  end

  def cascade_epic_to_descendants
    ids = descendant_ids
    Task.where(id: ids).update_all(epic_id: epic_id, updated_at: Time.current) if ids.any?
  end

  def refresh_project_progress = Projects::Progress.call(project)

  def due_date_not_before_start_date
    errors.add(:due_date, "can't be before the start date") if start_date && due_date && due_date < start_date
  end

  def reporter_is_active_organization_member
    return if reporter_id.blank? || organization_id.blank?

    errors.add(:reporter, "must be an active member of the organization") unless Membership.active.exists?(user_id: reporter_id, organization_id: organization_id)
  end

  def associations_in_same_organization
    errors.add(:project, "belongs to a different organization") if project && project.organization_id != organization_id
    errors.add(:task_status, "belongs to a different organization") if task_status && task_status.organization_id != organization_id
    errors.add(:task_category, "belongs to a different organization") if task_category && task_category.organization_id != organization_id
    errors.add(:sprint, "must belong to the same project") if sprint && (sprint.organization_id != organization_id || sprint.project_id != project_id)
    errors.add(:sprint, "is already completed") if sprint&.completed? && sprint_id_changed?
    errors.add(:epic, "must belong to the same project") if epic && (epic.organization_id != organization_id || epic.project_id != project_id)
  end

  def parent_is_valid
    return unless parent

    errors.add(:parent, "must be in the same project") if parent.project_id != project_id
    errors.add(:parent, "can't be the task itself") if persisted? && parent_id == id
    if persisted? && descendant_ids.include?(parent_id)
      errors.add(:parent, "can't be one of its own subtasks")
    elsif parent.depth >= MAX_DEPTH
      errors.add(:parent, "is nested too deeply (maximum #{MAX_DEPTH} levels)")
    end
  end

  def not_completed_while_blocked
    return unless persisted? && task_status_id_changed? && task_status&.done?

    open = unfinished_blockers.pluck(:number)
    errors.add(:task_status, "can't be Done while blocked by unfinished tasks (#{open.map { |n| "#{project.code}-#{n}" }.join(', ')})") if open.any?
  end
end
