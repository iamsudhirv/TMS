class TimeEntryPolicy < ApplicationPolicy
  def index? = can?("time.track") || can?("time.view_all")
  def create? = TaskPolicy.new(context, record.task).log_time?
  def destroy? = (owner? || context.org_admin?) && TaskPolicy.new(context, record.task).show?
  def view_all? = can?("time.view_all") || context.org_admin?

  private

  def owner? = record.user_id == context.user.id

  class Scope < Scope
    def resolve
      visible = scope.where(task_id: TaskPolicy::Scope.new(context, Task).resolve.select(:id))
      return visible if context.can?("time.view_all") || context.org_admin?
      return scope.none unless context.can?("time.track")

      visible.where(user_id: context.user.id)
    end
  end
end
