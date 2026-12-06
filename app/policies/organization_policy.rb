class OrganizationPolicy < ApplicationPolicy
  def show? = context.membership.present? || context.super_admin?
  def update? = can?("organization.manage")
  def settings? = can?("organization.settings")
  def destroy? = can?("organization.delete")
  def suspend? = context.super_admin?
  def view_audit_log? = can?("audit.view")
end
