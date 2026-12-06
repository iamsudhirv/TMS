class InvitationPolicy < ApplicationPolicy
  def index? = can?("users.manage")
  def create? = can?("users.manage")
  def destroy? = can?("users.manage") && record.pending?
  def resend? = destroy?

  class Scope < Scope
    def resolve = context.can?("users.manage") ? scope.all : scope.none
  end
end
