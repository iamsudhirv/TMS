class RolePolicy < ApplicationPolicy
  def index? = can?("users.view")
  def show? = index?
  def create? = can?("roles.manage")
  def update? = can?("roles.manage") && record.custom?
  def destroy? = update? && record.memberships.none? && record.invitations.none?

  class Scope < Scope
    def resolve = context.can?("users.view") ? scope.available_to(context.organization) : scope.none
  end
end
