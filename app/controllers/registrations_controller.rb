class RegistrationsController < PublicController
  before_action :redirect_signed_in_users

  def new
    @organization = Organization.new
    @user = User.new
  end

  def create
    result = Organizations::Register.call(
      organization_params: organization_params,
      user_params: user_params
    )

    if result.success?
      sign_in(result.user)
      redirect_to dashboard_path, notice: "Welcome to Tasku! Your organization is ready."
    else
      @organization = result.organization
      @user = result.user
      render :new, status: :unprocessable_entity
    end
  end

  private

  def redirect_signed_in_users
    redirect_to dashboard_path if user_signed_in?
  end

  def organization_params
    params.expect(organization: %i[name industry time_zone])
  end

  def user_params
    params.expect(user: %i[first_name last_name username email password password_confirmation])
  end
end
