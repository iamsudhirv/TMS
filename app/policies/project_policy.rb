class ProjectPolicy < ApplicationPolicy
  def index? = can?("projects.view")
  def show? = can?("projects.view") && visible?
  def create? = can?("projects.create")
  def update? = can?("projects.update") && manages?
  def archive? = update?
  def destroy? = can?("projects.delete")
  def manage_members? = can?("projects.manage_members") && manages?

  private

  def visible?
    can?("projects.view_all") || context.org_admin? || record.visibility == "organization" || member?
  end

  def member? = record.project_memberships.exists?(user_id: context.user.id)

  def manages?
    context.org_admin? || record.project_manager_id == context.user.id ||
      record.project_memberships.exists?(user_id: context.user.id, project_role: "manager")
  end

  class Scope < Scope
    def resolve
      return scope.none unless context.can?("projects.view")
      return scope.all if context.can?("projects.view_all") || context.org_admin?

      scope.where(visibility: "organization")
           .or(scope.where(id: ProjectMembership.where(user_id: context.user.id).select(:project_id)))
    end
  end
end
