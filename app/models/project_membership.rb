class ProjectMembership < ApplicationRecord
  include Tenant::Scoped

  ROLES = %w[manager lead member qa viewer].freeze

  belongs_to :project
  belongs_to :user

  validates :project_role, inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :project_id }
  validate :user_is_active_organization_member
  validate :project_in_same_organization

  before_destroy :keep_project_manager

  def manager? = project_role == "manager"

  def project_manager? = project.project_manager_id == user_id

  private

  def user_is_active_organization_member
    return if user_id.blank? || organization_id.blank?

    errors.add(:user, "must be an active member of the organization") unless Membership.active.exists?(user_id: user_id, organization_id: organization_id)
  end

  def project_in_same_organization
    errors.add(:project, "belongs to a different organization") if project && project.organization_id != organization_id
  end

  def keep_project_manager
    return unless project && !destroyed_by_association && project.project_manager_id == user_id

    errors.add(:base, "Assign another project manager before removing this member")
    throw :abort
  end
end
