module TenantHelpers
  # Creates an organization with one user holding the given system role.
  def create_org_with(role_key, org_attrs = {})
    org = create(:organization, org_attrs)
    user = create(:user)
    in_tenant(org) { create(:membership, organization: org, user: user, role: Role.system(role_key)) }
    [ org, user ]
  end
end
RSpec.configure { |c| c.include TenantHelpers }
