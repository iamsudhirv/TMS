module Invitations
  # Accepts an invitation either for a brand new user (user_params) or an existing signed-in user.
  class Accept
    Result = Struct.new(:user, :membership, :success?, :error, keyword_init: true)

    def self.call(...) = new(...).call

    def initialize(invitation:, user_params: nil, existing_user: nil)
      @invitation = invitation
      @user_params = user_params
      @existing_user = existing_user
    end

    def call
      return failure("This invitation is no longer valid.") unless @invitation.pending?
      return failure("This organization is not active.") unless @invitation.organization.active?

      user = @existing_user || User.new((@user_params || {}).merge(email: @invitation.email))
      return failure("This invitation was sent to a different email address.") if @existing_user && @existing_user.email.casecmp?(@invitation.email) == false

      membership = nil
      ActiveRecord::Base.transaction do
        user.save! if user.new_record?
        Tenant.with(@invitation.organization) do
          membership = Membership.find_or_initialize_by(organization: @invitation.organization, user: user)
          membership.assign_attributes(role: @invitation.role, status: "active", joined_at: Time.current)
          membership.save!
          Tenant.unscoped { @invitation.update!(accepted_at: Time.current) }
        end
      end
      Result.new(user: user, membership: membership, success?: true)
    rescue ActiveRecord::RecordInvalid => e
      Result.new(user: user, success?: false, error: e.record.errors.full_messages.to_sentence)
    end

    private

    def failure(message) = Result.new(success?: false, error: message)
  end
end
