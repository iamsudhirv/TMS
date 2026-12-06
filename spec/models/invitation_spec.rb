require "rails_helper"

RSpec.describe Invitation do
  let!(:org) { create(:organization) }
  let!(:inviter) { create(:user) }

  def build_invitation(**attrs)
    Tenant.with(org) { build(:invitation, organization: org, invited_by: inviter, **attrs) }
  end

  it "stores only a digest of the token" do
    invitation = build_invitation
    Tenant.with(org) { invitation.save! }
    expect(invitation.token).to be_present
    expect(invitation.token_digest).to eq(Invitation.digest(invitation.token))
    expect(invitation.token_digest).not_to eq(invitation.token)
    expect(Invitation.find_by_token(invitation.token)).to eq(invitation)
  end

  it "expires after seven days" do
    invitation = build_invitation
    Tenant.with(org) { invitation.save! }
    expect(invitation).to be_pending
    travel_to(8.days.from_now) { expect(invitation.status).to eq("expired") }
  end

  it "rejects duplicate pending invitations" do
    Tenant.with(org) { build_invitation(email: "a@example.test").save! }
    expect(Tenant.with(org) { build_invitation(email: "A@example.test").valid? }).to be false
  end

  it "rejects existing members" do
    member = create(:user)
    Tenant.with(org) { create(:membership, organization: org, user: member) }
    expect(Tenant.with(org) { build_invitation(email: member.email).valid? }).to be false
  end

  it "cannot use a role from another organization" do
    other = create(:organization)
    role = Role.create!(name: "Other role", organization: other)
    expect(Tenant.with(org) { build_invitation(role: role).valid? }).to be false
  end
end
