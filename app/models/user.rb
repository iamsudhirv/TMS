class User < ApplicationRecord
  devise :database_authenticatable, :recoverable, :rememberable, :validatable,
         :trackable, :lockable, :timeoutable

  has_one_attached :avatar

  has_many :memberships, dependent: :destroy
  has_many :organizations, through: :memberships

  validates :first_name, :last_name, presence: true, length: { maximum: 60 }
  validates :username, presence: true, length: { in: 3..30 },
                       format: { with: /\A[a-z0-9_.]+\z/i, message: "may only contain letters, numbers, dots and underscores" },
                       uniqueness: { case_sensitive: false }
  validates :time_zone, inclusion: { in: ActiveSupport::TimeZone::MAPPING.keys }, allow_blank: true
  validate :avatar_is_valid_image

  before_validation { self.email = email.to_s.strip.downcase }
  before_validation { self.username = username.to_s.strip.downcase }

  def full_name = "#{first_name} #{last_name}".strip

  def initials = "#{first_name.to_s[0]}#{last_name.to_s[0]}".upcase

  def active_memberships
    Tenant.unscoped { memberships.active.joins(:organization).merge(Organization.active).includes(:organization, :role).order(:created_at) }
  end

  # Organizations this user may switch into. Always resolved from memberships.
  def accessible_organizations
    return Organization.active.order(:name) if super_admin?

    Organization.active.where(id: Tenant.unscoped { memberships.active.select(:organization_id) }).order(:name)
  end

  def membership_for(organization)
    Tenant.unscoped { memberships.active.find_by(organization_id: organization.id) }
  end

  # Devise: users without any active membership (and not platform admins) cannot sign in.
  def active_for_authentication?
    super && (super_admin? || Tenant.unscoped { memberships.active.exists? })
  end

  def inactive_message
    locked_at? ? super : :deactivated
  end

  def preference(key, default = nil) = preferences.fetch(key.to_s, default)

  private

  def avatar_is_valid_image
    return unless avatar.attached?

    errors.add(:avatar, "must be a PNG, JPEG or WebP image") unless avatar.content_type.in?(%w[image/png image/jpeg image/webp])
    errors.add(:avatar, "must be smaller than 2 MB") if avatar.byte_size > 2.megabytes
  end
end
