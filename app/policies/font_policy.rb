# Headless policy for the Fonts page: organization admins (and anyone with organization.settings) manage fonts.
class FontPolicy < ApplicationPolicy
  def index? = manage?
  def create? = manage?
  def destroy? = manage?
  def default? = manage?
  def appearance? = manage?
  def search? = manage?

  private

  def manage? = can?("organization.settings") || context.org_admin?
end
