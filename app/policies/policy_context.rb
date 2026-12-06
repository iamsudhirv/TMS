# What Pundit passes to policies as `user`: the signed-in user plus their membership
# in the *current* (server-resolved) organization.
class PolicyContext
  attr_reader :user, :membership

  def initialize(user, membership)
    @user = user
    @membership = membership
  end

  def organization = Current.organization

  def super_admin? = user&.super_admin? || false

  def can?(key)
    return false unless user && organization

    super_admin? || membership&.permission?(key) || false
  end

  def org_admin? = super_admin? || membership&.organization_admin? || false
end
