# System roles have organization_id NULL and are shared; custom roles belong to one organization.
class Role < ApplicationRecord
  include Auditable

  belongs_to :organization, optional: true
  has_many :role_permissions, dependent: :destroy
  has_many :permissions, through: :role_permissions
  has_many :memberships, dependent: :restrict_with_error
  has_many :invitations, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 60 }
  validates :key, presence: true, uniqueness: { scope: :organization_id }
  validate :system_roles_are_global

  before_validation :assign_key, on: :create
  before_update :protect_system_role
  before_destroy :protect_system_role

  scope :available_to, ->(organization) { where(organization_id: [ nil, organization.id ]) }
  scope :ordered, -> { order(:rank, :name) }

  def self.system(key) = find_by!(organization_id: nil, key: key)

  def custom? = !system?

  def permission_keys
    @permission_keys ||= permissions.pluck(:key).to_set
  end

  def audit_organization = organization

  private

  def assign_key
    self.key = "custom_#{name.to_s.parameterize(separator: '_')}" if key.blank? && name.present?
  end

  def system_roles_are_global
    errors.add(:organization, "must be blank for system roles") if system? && organization_id.present?
    errors.add(:organization, "can't be blank for custom roles") if !system? && organization_id.blank?
  end

  def protect_system_role
    return unless system?

    errors.add(:base, "System roles cannot be changed")
    throw :abort
  end
end
