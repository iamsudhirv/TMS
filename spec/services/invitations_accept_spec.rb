require "rails_helper"

RSpec.describe Invitations::Accept do
  let!(:org) { create(:organization) }
  let!(:inviter) { create(:user) }
  let(:invitation) { Tenant.with(org) { create(:invitation, organization: org, invited_by: inviter, email: "new@example.test", role: Role.system("qa")) } }
  let(:user_params) { { first_name: "New", last_name: "Hire", username: "newhire", password: "password1234", password_confirmation: "password1234" } }

  it "creates the user and membership with the invited role" do
    result = described_class.call(invitation: invitation, user_params: user_params)
    expect(result).to be_success
    expect(result.user.email).to eq("new@example.test")
    expect(result.membership.role.key).to eq("qa")
    expect(invitation.reload.status).to eq("accepted")
  end

  it "cannot be used twice" do
    described_class.call(invitation: invitation, user_params: user_params)
    again = described_class.call(invitation: invitation.reload, user_params: user_params.merge(username: "other"))
    expect(again).not_to be_success
  end

  it "rejects revoked invitations" do
    Tenant.with(org) { invitation.revoke! }
    expect(described_class.call(invitation: invitation, user_params: user_params)).not_to be_success
  end

  it "refuses suspended organizations" do
    org.suspend!
    expect(described_class.call(invitation: invitation, user_params: user_params)).not_to be_success
  end

  it "forces the invited email regardless of submitted params" do
    result = described_class.call(invitation: invitation, user_params: user_params.merge(email: "attacker@example.test"))
    expect(result.user.email).to eq("new@example.test")
  end
end
