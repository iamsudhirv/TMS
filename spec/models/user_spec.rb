require "rails_helper"

RSpec.describe User do
  subject { build(:user) }

  it { is_expected.to validate_presence_of(:first_name) }
  it { is_expected.to validate_presence_of(:last_name) }
  it { is_expected.to validate_presence_of(:username) }

  it "enforces case-insensitive unique usernames" do
    create(:user, username: "jane")
    expect(build(:user, username: "JANE")).not_to be_valid
  end

  it "requires passwords of at least 10 characters" do
    expect(build(:user, password: "short", password_confirmation: "short")).not_to be_valid
  end

  it "cannot authenticate without an active membership" do
    user = create(:user)
    expect(user.active_for_authentication?).to be false
    org = create(:organization)
    in_tenant(org) { create(:membership, organization: org, user: user) }
    expect(user.active_for_authentication?).to be true
  end

  it "lists only organizations with an active membership" do
    user = create(:user)
    active_org = create(:organization)
    inactive_org = create(:organization)
    in_tenant(active_org) { create(:membership, organization: active_org, user: user) }
    in_tenant(inactive_org) { create(:membership, organization: inactive_org, user: user, status: "inactive") }
    expect(user.accessible_organizations).to contain_exactly(active_org)
  end

  it "gives platform admins every active organization" do
    org = create(:organization)
    expect(create(:user, super_admin: true).accessible_organizations).to include(org)
  end
end
