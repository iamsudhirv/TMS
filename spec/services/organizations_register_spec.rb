require "rails_helper"

RSpec.describe Organizations::Register do
  let(:org_params) { { name: "Globex Corp", industry: "Energy", time_zone: "UTC" } }
  let(:user_params) do
    { first_name: "Hank", last_name: "Scorpio", username: "hank", email: "hank@globex.test",
      password: "password1234", password_confirmation: "password1234" }
  end

  it "creates the organization, its admin user and an admin membership" do
    result = described_class.call(organization_params: org_params, user_params: user_params)
    expect(result).to be_success
    membership = Tenant.unscoped { Membership.find_by!(user: result.user) }
    expect(membership.organization).to eq(result.organization)
    expect(membership.role.key).to eq("org_admin")
    expect(result.organization.slug).to eq("globex-corp")
  end

  it "rolls back everything when the user is invalid" do
    expect {
      result = described_class.call(organization_params: org_params, user_params: user_params.merge(email: ""))
      expect(result).not_to be_success
      expect(result.user.errors[:email]).to be_present
    }.not_to change { [ Organization.count, User.count, Tenant.unscoped { Membership.count } ] }
  end

  it "generates unique slugs for duplicate names" do
    described_class.call(organization_params: org_params, user_params: user_params)
    second = described_class.call(organization_params: org_params, user_params: user_params.merge(username: "hank2", email: "h2@globex.test"))
    expect(second.organization.slug).not_to eq("globex-corp")
  end
end
