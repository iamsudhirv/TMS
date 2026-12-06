class MembershipPolicy < ApplicationPolicy
  def index? = can?("users.view")
  def show? = index?
  def update? = can?("users.manage") && !self_demotion?
  def destroy? = update?

  def deactivate? = can?("users.manage") && record.user_id != context.user.id

  private

  def self_demotion? = record.respond_to?(:user_id) && record.user_id == context.user.id

  class Scope < Scope
    def resolve = context.can?("users.view") ? scope.all : scope.none
  end
end
