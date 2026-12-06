class InvitationsController < ApplicationController
  def new
    @invitation = Invitation.new
    authorize @invitation
    @roles = assignable_roles
  end

  def create
    @invitation = Invitation.new
    authorize @invitation
    @roles = assignable_roles
    # Only roles this organization may hand out are accepted; anything else is rejected outright.
    role = @roles.find_by(id: invitation_params[:role_id])
    return render_invalid_role unless role

    result = Invitations::Create.call(organization: Current.organization, invited_by: current_user,
                                      email: invitation_params[:email], role: role)
    if result.success?
      redirect_to members_path, notice: "Invitation sent to #{result.invitation.email}."
    else
      @invitation = result.invitation
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    @invitation = Invitation.find(params[:id])
    authorize @invitation
    @invitation.revoke!
    redirect_to members_path, notice: "Invitation revoked."
  end

  def resend
    @invitation = Invitation.find(params[:id])
    authorize @invitation, :resend?
    # A fresh token replaces the old one so previously sent links stop working.
    @invitation.revoke!
    result = Invitations::Create.call(organization: Current.organization, invited_by: current_user,
                                      email: @invitation.email, role: @invitation.role)
    redirect_to members_path, notice: result.success? ? "Invitation re-sent." : result.invitation.errors.full_messages.to_sentence
  end

  private

  def render_invalid_role
    @invitation = Invitation.new(email: invitation_params[:email])
    @invitation.errors.add(:role, "is not available")
    render :new, status: :unprocessable_entity
  end

  # Super Admin is a platform role and can never be handed out through an invitation.
  def assignable_roles = policy_scope(Role).where.not(key: "super_admin").ordered

  def invitation_params = params.expect(invitation: %i[email role_id])
end
