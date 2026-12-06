class Membership < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  STATUSES = %w[active inactive].freeze

  belongs_to :user
  belongs_to :role

  validates :status, inclusion: { in: STATUSES }
  validates :user_id, uniqueness: { scope: :organization_id }
  validate :role_belongs_to_organization
  validate :organization_keeps_an_admin, on: :update

  scope :active, -> { where(status: "active") }
  scope :inactive, -> { where(status: "inactive") }

  def active? = status == "active"

  def permission?(key) = role.permission_keys.include?(key.to_s)

  def organization_admin? = role.key == "org_admin"

  def deactivate! = update!(status: "inactive")

  def activate! = update!(status: "active")

  private

  def role_belongs_to_organization
    return if role.nil? || role.organization_id.nil? || role.organization_id == organization_id

    errors.add(:role, "is not available in this organization")
  end

  # An organization must always keep at least one active admin.
  def organization_keeps_an_admin
    admin_before = Role.find_by(id: role_id_was)&.key == "org_admin" && status_was == "active"
    admin_after = role&.key == "org_admin" && status == "active"
    return unless admin_before && !admin_after

    others = Membership.active.joins(:role).where(roles: { key: "org_admin" }).where.not(id: id).exists?
    errors.add(:base, "An organization needs at least one active admin") unless others
  end
end
