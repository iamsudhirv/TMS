class OrganizationSwitchesController < ApplicationController
  def create
    skip_authorization
    # Only organizations the user has an active membership in (or all, for platform admins).
    organization = current_user.accessible_organizations.find_by!(slug: params[:slug])
    session[:organization_id] = organization.id
    redirect_to dashboard_path, notice: "Switched to #{organization.name}."
  end
end
