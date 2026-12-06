require "rails_helper"

RSpec.describe Membership do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }

  it "grants permissions through its role" do
    expect(admin_membership.permission?("users.manage")).to be true
    viewer = in_tenant(org) { create(:membership, organization: org, role: Role.system("viewer")) }
    expect(viewer.permission?("users.manage")).to be false
    expect(viewer.permission?("projects.view")).to be true
  end

  it "keeps at least one active organization admin" do
    in_tenant(org) do
      expect(admin_membership.update(status: "inactive")).to be false
      expect(admin_membership.errors.full_messages.join).to match(/at least one active admin/)
      second = create(:membership, organization: org, role: Role.system("org_admin"))
      expect(admin_membership.reload.update(status: "inactive")).to be true
      expect(second.reload.update(role: Role.system("viewer"))).to be false
    end
  end

  it "is unique per user and organization" do
    in_tenant(org) { expect(build(:membership, organization: org, user: admin)).not_to be_valid }
  end

  it "audits changes" do
    in_tenant(org) do
      expect { create(:membership, organization: org) }.to change(ActivityLog, :count).by(1)
      expect(ActivityLog.recent.first).to have_attributes(action: "created", trackable_type: "Membership")
    end
  end
end
