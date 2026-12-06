class SprintPolicy < ApplicationPolicy
  def index? = can?("tasks.view")
  def show? = can?("tasks.view") && project_visible?
  def create? = can?("tasks.update") && project_writable?
  def update? = create?
  def start? = create? && record.planned?
  def complete? = create? && record.active?
  def manage_tasks? = create? && !record.completed?
  def destroy? = can?("tasks.delete") && project_writable? && !record.active?

  private

  def project = record.project

  def project_visible? = project && ProjectPolicy.new(context, project).show?

  def project_writable? = project_visible? && !project.archived? && project.role_of(context.user) != "viewer"

  class Scope < Scope
    def resolve
      return scope.none unless context.can?("tasks.view")

      scope.where(project_id: ProjectPolicy::Scope.new(context, Project).resolve.select(:id))
    end
  end
end
