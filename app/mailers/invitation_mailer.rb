class InvitationMailer < ApplicationMailer
  def invite(invitation_id, token)
    @invitation = Tenant.unscoped { Invitation.includes(:organization, :role, :invited_by).find(invitation_id) }
    @organization = @invitation.organization
    @url = invitation_acceptance_url(token: token)
    mail to: @invitation.email, subject: "#{@invitation.invited_by.full_name} invited you to #{@organization.name} on Tasku"
  end
end
