module Organizations
  # Creates an organization together with its first admin in a single transaction.
  class Register
    Result = Struct.new(:organization, :user, :success?, keyword_init: true)

    def self.call(...) = new(...).call

    def initialize(organization_params:, user_params:)
      @organization_params = organization_params
      @user_params = user_params
    end

    def call
      Rbac::Seeder.call if Role.where(organization_id: nil).none?

      organization = Organization.new(@organization_params)
      user = User.new(@user_params)

      ActiveRecord::Base.transaction do
        organization.save!
        user.save!
        Tenant.with(organization) do
          Membership.create!(organization: organization, user: user, role: Role.system("org_admin"),
                             status: "active", joined_at: Time.current)
        end
      end
      Result.new(organization: organization, user: user, success?: true)
    rescue ActiveRecord::RecordInvalid
      # Surface errors from both records on the form
      organization.valid?
      user.valid?
      Result.new(organization: organization, user: user, success?: false)
    end
  end
end
