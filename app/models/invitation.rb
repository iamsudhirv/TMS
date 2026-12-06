class Invitation < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  EXPIRY = 7.days

  belongs_to :role
  belongs_to :invited_by, class_name: "User"

  attr_reader :token

  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validate :role_belongs_to_organization
  validate :no_pending_duplicate, on: :create
  validate :not_already_a_member, on: :create

  before_validation :normalize_email
  before_validation :generate_token, on: :create

  scope :pending, -> { where(accepted_at: nil, revoked_at: nil).where("expires_at > ?", Time.current) }

  def self.digest(raw) = Digest::SHA256.hexdigest(raw.to_s)

  # Invitation links are unguessable; lookup happens before any tenant context exists.
  def self.find_by_token(raw)
    return if raw.blank?

    Tenant.unscoped { find_by(token_digest: digest(raw)) }
  end

  def pending? = accepted_at.nil? && revoked_at.nil? && expires_at.future?

  def expired? = accepted_at.nil? && revoked_at.nil? && expires_at.past?

  def status
    return "accepted" if accepted_at
    return "revoked" if revoked_at
    return "expired" if expires_at.past?

    "pending"
  end

  def revoke! = update!(revoked_at: Time.current)

  private

  def normalize_email
    self.email = email.to_s.strip.downcase
  end

  def generate_token
    @token = SecureRandom.urlsafe_base64(32)
    self.token_digest = self.class.digest(@token)
    self.expires_at ||= EXPIRY.from_now
  end

  def role_belongs_to_organization
    return if role.nil? || role.organization_id.nil? || role.organization_id == organization_id

    errors.add(:role, "is not available in this organization")
  end

  def no_pending_duplicate
    errors.add(:email, "already has a pending invitation") if Invitation.pending.where("lower(email) = ?", email).exists?
  end

  def not_already_a_member
    user = User.find_by("lower(email) = ?", email)
    errors.add(:email, "already belongs to this organization") if user && Membership.exists?(user_id: user.id)
  end
end
