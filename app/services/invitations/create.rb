module Invitations
  class Create
    Result = Struct.new(:invitation, :success?, keyword_init: true)

    def self.call(...) = new(...).call

    def initialize(organization:, invited_by:, email:, role:)
      @organization = organization
      @invited_by = invited_by
      @email = email
      @role = role
    end

    def call
      invitation = Tenant.with(@organization) do
        Invitation.new(organization: @organization, invited_by: @invited_by, email: @email, role: @role)
      end
      saved = Tenant.with(@organization) { invitation.save }
      InvitationMailer.invite(invitation.id, invitation.token).deliver_later if saved
      Result.new(invitation: invitation, success?: saved)
    end
  end
end
