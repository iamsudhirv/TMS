class Organization < ApplicationRecord
  include Auditable

  STATUSES = %w[active suspended deleted].freeze
  WEEKDAYS = %w[Sunday Monday Tuesday Wednesday Thursday Friday Saturday].freeze
  DATE_FORMATS = {
    "%d %b %Y" => "27 Nov 2026", "%m/%d/%Y" => "11/27/2026",
    "%d/%m/%Y" => "27/11/2026", "%Y-%m-%d" => "2026-11-27"
  }.freeze

  COMPANY_SIZES = [ "1–10", "11–50", "51–200", "201–500", "501–1000", "1000+" ].freeze
  CURRENCIES = { "INR" => [ "Indian Rupee", "₹" ], "USD" => [ "US Dollar", "$" ], "EUR" => [ "Euro", "€" ], "GBP" => [ "British Pound", "£" ],
                 "AED" => [ "UAE Dirham", "AED " ], "SAR" => [ "Saudi Riyal", "SAR " ], "SGD" => [ "Singapore Dollar", "S$" ], "AUD" => [ "Australian Dollar", "A$" ],
                 "CAD" => [ "Canadian Dollar", "C$" ], "JPY" => [ "Japanese Yen", "¥" ], "CNY" => [ "Chinese Yuan", "CN¥" ], "CHF" => [ "Swiss Franc", "CHF " ],
                 "ZAR" => [ "South African Rand", "R" ], "BRL" => [ "Brazilian Real", "R$" ] }.freeze
  WEEK_STARTS = { 0 => "Sunday", 1 => "Monday", 6 => "Saturday" }.freeze
  TIME_FORMATS = { "24" => "24-hour (17:30)", "12" => "12-hour (5:30 PM)" }.freeze
  MONTHS = %w[January February March April May June July August September October November December].freeze
  SETTING_DEFAULTS = { "currency" => "USD", "week_start" => 1, "time_format" => "24", "default_task_priority" => "medium", "default_project_visibility" => "organization",
                       "require_due_date" => false, "require_hours_required" => false, "due_reminders" => true, "export_retention_days" => 7,
                       "epic_label" => "Epic", "story_label" => "Story" }.freeze
  EPIC_LABEL_FORMAT = /\A[\p{L}\p{N}][\p{L}\p{N} \-&\/]*\z/

  # Extra organization data lives in the `settings` JSON column (no schema change per setting).
  store_accessor :settings, :legal_name, :tax_id, :registration_number, :company_size, :founded_year, :fiscal_year_start_month, :support_email,
                 :time_format, :currency, :week_start, :default_task_priority, :default_project_visibility, :require_due_date, :require_hours_required,
                 :due_reminders, :export_retention_days, :epic_label, :epic_label_plural, :story_label, :story_label_plural

  has_one_attached :logo

  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :roles, dependent: :destroy
  has_many :invitations, dependent: :destroy
  has_many :activity_logs, dependent: :destroy

  validates :name, presence: true, length: { maximum: 120 }
  validates :slug, presence: true, uniqueness: true, format: { with: /\A[a-z0-9][a-z0-9-]*\z/ }
  validates :status, inclusion: { in: STATUSES }
  validates :time_zone, inclusion: { in: ActiveSupport::TimeZone::MAPPING.keys }
  validates :date_format, inclusion: { in: DATE_FORMATS.keys }
  validates :contact_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validate :logo_is_valid_image
  validate :working_days_valid
  validates :legal_name, length: { maximum: 120 }
  validates :tax_id, :registration_number, length: { maximum: 40 }, format: { with: /\A[A-Za-z0-9 \-\/.]*\z/, message: "can only use letters, numbers, spaces, dashes, dots and slashes" }
  validates :company_size, inclusion: { in: COMPANY_SIZES }, allow_blank: true
  validates :founded_year, numericality: { only_integer: true, in: 1800..Date.current.year }, allow_nil: true
  validates :fiscal_year_start_month, numericality: { only_integer: true, in: 1..12 }, allow_nil: true
  validates :support_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :time_format, inclusion: { in: TIME_FORMATS.keys }, allow_nil: true
  validates :currency, inclusion: { in: CURRENCIES.keys }, allow_nil: true
  validates :week_start, inclusion: { in: WEEK_STARTS.keys }, allow_nil: true
  validates :default_task_priority, inclusion: { in: %w[critical high medium low] }, allow_nil: true
  validates :default_project_visibility, inclusion: { in: %w[organization private] }, allow_nil: true
  validates :epic_label, :epic_label_plural, :story_label, :story_label_plural, length: { maximum: 30 }, format: { with: EPIC_LABEL_FORMAT, message: "can only use letters, numbers, spaces, dashes, & and /" }, allow_nil: true
  validates :export_retention_days, numericality: { only_integer: true, in: 1..30 }, allow_nil: true

  before_validation :assign_slug, on: :create
  before_validation :clean_working_days
  before_validation :normalize_settings

  scope :kept, -> { where(discarded_at: nil) }
  scope :active, -> { kept.where(status: "active") }

  def active? = status == "active" && discarded_at.nil?

  def suspended? = status == "suspended"

  def suspend! = update!(status: "suspended", suspended_at: Time.current)

  def reactivate! = update!(status: "active", suspended_at: nil)

  def soft_delete! = update!(status: "deleted", discarded_at: Time.current)

  def working_day_names = working_days.map { |d| WEEKDAYS[d] }

  def audit_organization = self

  # ---- typed readers for the JSON settings (with defaults) -------------------------------------
  def currency_code = settings.to_h["currency"].presence || SETTING_DEFAULTS["currency"]
  def currency_symbol = CURRENCIES.fetch(currency_code, [ nil, "" ]).last
  def week_start_day = (settings.to_h["week_start"].presence || SETTING_DEFAULTS["week_start"]).to_i
  def week_start_name = WEEK_STARTS.fetch(week_start_day, "Monday")
  def time_format_24h? = (settings.to_h["time_format"].presence || SETTING_DEFAULTS["time_format"]) == "24"
  def default_priority = settings.to_h["default_task_priority"].presence || SETTING_DEFAULTS["default_task_priority"]
  def default_visibility = settings.to_h["default_project_visibility"].presence || SETTING_DEFAULTS["default_project_visibility"]
  def require_due_date? = flag("require_due_date")
  def require_hours_required? = flag("require_hours_required")
  def due_reminders? = flag("due_reminders")
  def retention_days = (settings.to_h["export_retention_days"].presence || SETTING_DEFAULTS["export_retention_days"]).to_i.clamp(1, 30)
  # What this organization calls an "epic" (singular / plural), e.g. "Module" / "Modules".
  def epic_label = settings.to_h["epic_label"].presence || SETTING_DEFAULTS["epic_label"]
  def epic_label_plural = settings.to_h["epic_label_plural"].presence || epic_label.pluralize
  def story_label = settings.to_h["story_label"].presence || SETTING_DEFAULTS["story_label"]
  def story_label_plural = settings.to_h["story_label_plural"].presence || story_label.pluralize
  def fiscal_year_start_name
    month = settings.to_h["fiscal_year_start_month"]
    MONTHS[month.to_i - 1] if month.present? && month.to_i.between?(1, 12)
  end

  def to_param = slug

  private

  def assign_slug
    return if slug.present?

    base = name.to_s.parameterize.presence || "org"
    candidate = base
    candidate = "#{base}-#{SecureRandom.hex(2)}" while Organization.exists?(slug: candidate)
    self.slug = candidate
  end

  def flag(key)
    value = settings.to_h.fetch(key, SETTING_DEFAULTS[key])
    ActiveModel::Type::Boolean.new.cast(value) || false
  end

  # Forms send strings; store real booleans/integers and drop blanks so defaults apply.
  def normalize_settings
    s = settings.to_h.dup
    %w[legal_name tax_id registration_number company_size support_email epic_label epic_label_plural story_label story_label_plural time_format currency default_task_priority default_project_visibility].each do |key|
      s[key] = s[key].to_s.strip.presence if s.key?(key)
    end
    %w[founded_year fiscal_year_start_month week_start export_retention_days].each do |key|
      s[key] = s[key].to_s.strip.presence&.then { |v| v.match?(/\A-?\d+\z/) ? v.to_i : v } if s.key?(key)
    end
    %w[require_due_date require_hours_required due_reminders].each { |key| s[key] = ActiveModel::Type::Boolean.new.cast(s[key]) || false if s.key?(key) }
    self.settings = s.reject { |_, v| v.nil? }
  end

  def clean_working_days
    self.working_days = Array(working_days).compact_blank.map(&:to_i).uniq.sort
  end

  def working_days_valid
    errors.add(:working_days, "must be between Sunday and Saturday") unless working_days.all? { |d| (0..6).cover?(d) }
  end

  def logo_is_valid_image
    return unless logo.attached?

    errors.add(:logo, "must be a PNG, JPEG or WebP image") unless logo.content_type.in?(%w[image/png image/jpeg image/webp])
    errors.add(:logo, "must be smaller than 2 MB") if logo.byte_size > 2.megabytes
  end
end
