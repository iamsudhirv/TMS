# Resolves Current.organization / Current.membership from the *authenticated user's*
# memberships. Nothing here reads an organization id from request params.
module TenantContext
  extend ActiveSupport::Concern

  included do
    before_action :authenticate_user!
    before_action :set_current_tenant
    around_action :apply_organization_week_start
    helper_method :current_organization, :current_membership, :policy_context
  end

  def pundit_user = policy_context

  def policy_context = @policy_context ||= PolicyContext.new(current_user, Current.membership)
  def current_organization = Current.organization
  def current_membership = Current.membership

  private

  # Calendars, timesheets and weekly reports follow the organization's first day of the week for this request only.
  def apply_organization_week_start
    day = Current.organization&.week_start_day
    Date.beginning_of_week = { 0 => :sunday, 6 => :saturday }.fetch(day, :monday) if day
    yield
  ensure
    Thread.current[:beginning_of_week] = nil # back to the app default (Monday)
  end

  def set_current_tenant
    Current.user = current_user
    Current.ip_address = request.remote_ip

    organization = resolve_organization
    if organization.nil?
      sign_out(current_user)
      redirect_to new_user_session_path, alert: "You don't have access to an active organization."
      return
    end

    Current.organization = organization
    Current.membership = current_user.membership_for(organization)
    session[:organization_id] = organization.id
    Time.zone = Current.membership&.user&.time_zone.presence || current_user.time_zone.presence || organization.time_zone
  end

  def resolve_organization
    accessible = current_user.accessible_organizations
    (session[:organization_id] && accessible.find_by(id: session[:organization_id])) || accessible.first
  end
end
