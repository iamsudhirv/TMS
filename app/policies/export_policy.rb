# Exports are private to the person who asked for them; what they may export follows their normal permissions.
class ExportPolicy < ApplicationPolicy
  def index? = can?("tasks.view") || can?("time.track") || can?("time.view_all") || can?("reports.view")

  def create?
    case record.kind
    when "tasks" then can?("tasks.view")
    when "timesheet" then can?("time.track") || can?("time.view_all")
    when "mis" then can?("reports.view")
    else false
    end
  end

  def show? = owner?
  def destroy? = owner?

  private

  def owner? = record.user_id == context.user.id

  class Scope < Scope
    def resolve = scope.where(user_id: context.user.id)
  end
end
