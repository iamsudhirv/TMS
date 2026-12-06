class Project < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  STATUSES = %w[planning active on_hold completed cancelled archived].freeze
  PRIORITIES = %w[critical high medium low].freeze
  VISIBILITIES = %w[organization private].freeze

  belongs_to :project_manager, class_name: "User"
  belongs_to :project_category, optional: true
  has_many :project_memberships, dependent: :destroy
  has_many :members, through: :project_memberships, source: :user
  has_many :project_tags, dependent: :destroy
  has_many :epics, dependent: :destroy
  has_many :sprints, dependent: :destroy
  has_many :tasks, dependent: :destroy
  has_many :time_entries, dependent: :destroy

  has_one_attached :logo

  attr_writer :tag_list

  validates :name, presence: true, length: { maximum: 120 }
  validates :code, presence: true, format: { with: /\A[A-Z][A-Z0-9]{1,9}\z/, message: "must be 2–10 letters/digits, starting with a letter" },
                   uniqueness: { scope: :organization_id }
  validates :status, inclusion: { in: STATUSES }
  validates :priority, inclusion: { in: PRIORITIES }
  validates :visibility, inclusion: { in: VISIBILITIES }
  validates :completion_percentage, numericality: { only_integer: true, in: 0..100 }
  validates :budget, :estimated_hours, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validate :due_date_not_before_start_date
  validate :manager_is_active_organization_member
  validate :category_in_same_organization
  validate :logo_is_valid_image

  before_validation { self.code = code.to_s.strip.upcase }
  after_save :ensure_manager_membership
  after_save :sync_tags

  scope :open, -> { where.not(status: %w[completed cancelled archived]) }
  scope :ordered, -> { order(:name) }

  def archived? = status == "archived"

  def archive! = update!(status: "archived", archived_at: Time.current)

  def unarchive! = update!(status: "active", archived_at: nil)

  def tag_list = @tag_list || project_tags.map(&:name).join(", ")

  def category_name = project_category&.name

  def category_name=(value)
    name = value.to_s.strip
    self.project_category = name.blank? ? nil : ProjectCategory.find_or_create_by(name: name, organization_id: organization_id || Current.organization_id)
  end

  def overdue? = due_date.present? && due_date < Date.current && !status.in?(%w[completed cancelled archived])

  def days_remaining = due_date && (due_date - Date.current).to_i

  # Atomically hands out the next per-project task number (WEB-1, WEB-2, ...).
  def next_task_number!
    # One atomic statement: safe under concurrency and with an in-memory project that has unsaved changes.
    number = self.class.connection.select_value(
      self.class.sanitize_sql_array([ "UPDATE projects SET task_sequence = task_sequence + 1 WHERE id = ? RETURNING task_sequence", id ])
    ).to_i
    self.task_sequence = number
    clear_attribute_changes([ :task_sequence ])
    number
  end

  def role_of(user) = project_memberships.find_by(user_id: user.id)&.project_role

  private

  def due_date_not_before_start_date
    errors.add(:due_date, "can't be before the start date") if start_date && due_date && due_date < start_date
  end

  def manager_is_active_organization_member
    return if project_manager_id.blank? || organization_id.blank?

    errors.add(:project_manager, "must be an active member of the organization") unless Membership.active.exists?(user_id: project_manager_id, organization_id: organization_id)
  end

  def category_in_same_organization
    errors.add(:project_category, "belongs to a different organization") if project_category && project_category.organization_id != organization_id
  end

  def logo_is_valid_image
    return unless logo.attached?

    errors.add(:logo, "must be a PNG, JPEG or WebP image") unless logo.content_type.in?(%w[image/png image/jpeg image/webp])
    errors.add(:logo, "must be smaller than 2 MB") if logo.byte_size > 2.megabytes
  end

  def ensure_manager_membership
    return unless saved_change_to_project_manager_id? || saved_change_to_id?

    membership = project_memberships.find_or_initialize_by(user_id: project_manager_id)
    membership.update!(project_role: "manager") unless membership.persisted? && membership.manager?
  end

  def sync_tags
    return if @tag_list.nil?

    wanted = @tag_list.split(",").map { |t| t.strip.downcase }.reject(&:blank?).uniq.first(20)
    project_tags.where.not(name: wanted).destroy_all
    (wanted - project_tags.reload.map(&:name)).each { |t| project_tags.create!(name: t) }
    @tag_list = nil
  end
end
