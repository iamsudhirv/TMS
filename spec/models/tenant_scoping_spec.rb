require "rails_helper"

RSpec.describe "Tenant scoping" do
  let!(:org_a) { create(:organization) }
  let!(:org_b) { create(:organization) }
  let(:admin) { create(:user) }

  before do
    in_tenant(org_a) { create(:membership, organization: org_a, user: admin, role: Role.system("org_admin")) }
    in_tenant(org_b) { create(:membership, organization: org_b, user: create(:user), role: Role.system("org_admin")) }
  end

  it "only returns records of the current organization" do
    in_tenant(org_a) { expect(Membership.pluck(:organization_id).uniq).to eq([ org_a.id ]) }
    in_tenant(org_b) { expect(Membership.pluck(:organization_id).uniq).to eq([ org_b.id ]) }
  end

  it "fails closed when there is no tenant context" do
    expect(Membership.count).to eq(0)
  end

  it "cannot find another organization's record by id" do
    other = Tenant.unscoped { Membership.find_by!(organization: org_b) }
    in_tenant(org_a) { expect { Membership.find(other.id) }.to raise_error(ActiveRecord::RecordNotFound) }
  end

  it "rejects creating a record for a different organization than the current context" do
    in_tenant(org_a) do
      membership = Membership.new(organization: org_b, user: create(:user), role: Role.system("viewer"))
      expect(membership).not_to be_valid
      expect(membership.errors[:organization]).to be_present
    end
  end

  it "fills the organization from the current context" do
    in_tenant(org_a) do
      membership = Membership.new(user: create(:user), role: Role.system("viewer"))
      membership.valid?
      expect(membership.organization).to eq(org_a)
    end
  end

  it "bypasses scoping only inside Tenant.unscoped" do
    expect(Tenant.unscoped { Membership.count }).to eq(2)
  end

  it "keeps custom roles private to their organization" do
    role = Role.create!(name: "Auditor", organization: org_a)
    expect(Role.available_to(org_a)).to include(role)
    expect(Role.available_to(org_b)).not_to include(role)
  end

  it "does not let a membership use another organization's custom role" do
    role = Role.create!(name: "Auditor", organization: org_a)
    in_tenant(org_b) do
      membership = Membership.new(organization: org_b, user: create(:user), role: role)
      expect(membership).not_to be_valid
    end
  end
end
