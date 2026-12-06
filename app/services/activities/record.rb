module Activities
  class Record
    def self.call(...) = new(...).call

    def initialize(trackable:, action:, previous: {}, current: {}, organization: nil, user: Current.user)
      @trackable = trackable
      @action = action
      @previous = previous
      @current = current
      @organization = organization || (trackable.respond_to?(:audit_organization) ? trackable.audit_organization : nil)
      @user = user
    end

    def call
      return unless @organization

      Tenant.with(@organization) do
        ActivityLog.create!(
          organization: @organization, user: @user, trackable: @trackable, action: @action,
          previous_values: @previous, new_values: @current, ip_address: Current.ip_address
        )
      end
    end
  end
end
