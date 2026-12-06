class OrganizationsController < ApplicationController
  include StagesUploads

  before_action :set_organization

  def show
    authorize @organization
    @members_count = Membership.active.count
    @overview = Organizations::Overview.call(organization: @organization, tasks: policy_scope(Task), projects: policy_scope(Project), entries: policy_scope(TimeEntry),
                                             include_usage: policy(@organization).settings?)
    @recent_activity = ActivityLog.with_targets(policy_scope(ActivityLog).recent.limit(6)) if policy(ActivityLog).index?
    @default_font = UiFont.find(UiFont.resolve(nil))
    @custom_fonts_count = CustomFont.count
  end

  def edit
    authorize @organization
  end

  def update
    authorize @organization
    @organization.logo.purge if params[:remove_logo] == "1"
    if @organization.update(profile_params)
      logo = params.dig(:organization, :logo)
      result = logo.present? ? stage_upload(@organization, "logo", logo) : nil
      flash[:alert] = result.errors.to_sentence if result&.errors&.any?
      redirect_to organization_path, notice: result&.any? ? "Organization profile updated. The logo is being processed." : "Organization profile updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize @organization
    @organization.soft_delete!
    reset_session
    redirect_to new_user_session_path, notice: "Organization deleted."
  end

  def suspend
    authorize @organization
    @organization.suspend!
    redirect_to organization_path, notice: "Organization suspended."
  end

  def reactivate
    authorize @organization, :suspend?
    @organization.reactivate!
    redirect_to organization_path, notice: "Organization reactivated."
  end

  private

  # Always the server-resolved tenant – no id in the URL.
  def set_organization = @organization = Organization.find(Current.organization_id)

  def profile_params
    params.expect(organization: %i[name description industry contact_email contact_phone website address legal_name tax_id registration_number company_size founded_year fiscal_year_start_month support_email])
  end
end
