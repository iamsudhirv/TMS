class InvitationAcceptancesController < PublicController
  before_action :load_invitation

  def show
    @user = User.new(email: @invitation.email)
  end

  def create
    existing = Tenant.unscoped { User.find_by("lower(email) = ?", @invitation.email) }
    if existing
      return redirect_to new_user_session_path, alert: "Sign in as #{@invitation.email} to accept this invitation." unless current_user_matches?(existing)

      result = Invitations::Accept.call(invitation: @invitation, existing_user: existing)
    else
      result = Invitations::Accept.call(invitation: @invitation, user_params: user_params)
    end

    if result.success?
      session[:organization_id] = @invitation.organization_id
      sign_in(result.user)
      redirect_to dashboard_path, notice: "Welcome to #{@invitation.organization.name}!"
    else
      @user = result.user || User.new(email: @invitation.email)
      @error = result.error
      render :show, status: :unprocessable_entity
    end
  end

  private

  def load_invitation
    @invitation = Invitation.find_by_token(params[:token])
    return if @invitation&.pending? && @invitation.organization.active?

    render :invalid, status: :gone
  end

  def current_user_matches?(existing) = user_signed_in? && current_user.id == existing.id

  def user_params
    params.expect(user: %i[first_name last_name username password password_confirmation])
  end
end
