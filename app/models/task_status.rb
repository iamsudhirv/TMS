class TaskStatus < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  CATEGORIES = %w[todo in_progress done].freeze
  CATEGORY_LABELS = { "todo" => "To do", "in_progress" => "In progress", "done" => "Done" }.freeze
  COLORS = %w[slate sky indigo emerald amber orange rose violet].freeze
  DEFAULTS = [
    { name: "To Do", category: "todo", color: "slate" },
    { name: "In Progress", category: "in_progress", color: "sky" },
    { name: "In Review", category: "in_progress", color: "violet" },
    { name: "Blocked", category: "in_progress", color: "rose" },
    { name: "Done", category: "done", color: "emerald" }
  ].freeze

  # Statuses that mean "a pull request exists" ("PR Created", "PR Review", "Pull request raised"…): the board shows links there.
  PR_STATUS = /\bPR\b|pull[ -]?request|merge[ -]?request/i

  has_many :tasks, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :category, inclusion: { in: CATEGORIES }
  validates :color, inclusion: { in: COLORS }

  before_create { self.position = (self.class.maximum(:position) || -1) + 1 if position.to_i.zero? }

  scope :ordered, -> { order(:position, :id) }

  def done? = category == "done"

  # Idempotent: gives an organization the default workflow the first time it needs one.
  def self.ensure_defaults!
    return if exists?

    DEFAULTS.each_with_index { |attrs, i| create!(attrs.merge(position: i)) }
  end

  READY_FOR_QA = "Ready for QA".freeze

  # The organization's "Ready for QA" column, created on first use so existing organizations get it without a migration.
  def self.ready_for_qa!
    find_by("lower(name) = ?", READY_FOR_QA.downcase) ||
      create!(name: READY_FOR_QA, category: "in_progress", color: "amber", position: (maximum(:position) || 0) + 1)
  end

  VERIFICATION = "Reporter Verification".freeze

  # The column a ticket waits in after QA approves it, until its reporter verifies and closes it.
  def self.awaiting_verification!
    find_by("lower(name) = ?", VERIFICATION.downcase) ||
      create!(name: VERIFICATION, category: "in_progress", color: "violet", position: (maximum(:position) || 0) + 1)
  end

  def self.back_to_development = ordered.where(category: "in_progress").where.not("lower(name) IN (?)", [ READY_FOR_QA, VERIFICATION ].map(&:downcase)).first || default
  def self.completed = ordered.where(category: "done").first

  def pull_request_stage? = name.match?(PR_STATUS)
  def ready_for_qa? = name.casecmp?(READY_FOR_QA)

  def self.default = ordered.first
end
