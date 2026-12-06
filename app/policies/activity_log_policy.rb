class ActivityLogPolicy < ApplicationPolicy
  def index? = can?("audit.view")

  class Scope < Scope
    def resolve = context.can?("audit.view") ? scope.all : scope.none
  end
end
