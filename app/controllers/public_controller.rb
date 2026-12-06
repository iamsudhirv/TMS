# Base for unauthenticated pages (login, registration, password reset, invitation acceptance).
# Devise controllers inherit from this, so they never go through tenant resolution.
class PublicController < ActionController::Base
  layout "auth"
  allow_browser versions: :modern

  private

  # Signing in lands on the dashboard (or the page the person was trying to open), never on the public home page.
  def after_sign_in_path_for(resource) = stored_location_for(resource) || dashboard_path
end
