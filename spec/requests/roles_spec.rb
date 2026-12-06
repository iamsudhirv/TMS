require "rails_helper"

RSpec.describe "Roles", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }

  before do
    in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) }
    sign_in admin
  end

  it "lists system roles" do
    get roles_path
    expect(response.body).to include("Organization Admin", "Viewer")
  end

  it "creates a custom role with permissions" do
    perm_ids = Permission.where(key: %w[projects.view tasks.view]).pluck(:id)
    post roles_path, params: { role: { name: "Contractor", description: "External", permission_ids: [ "" ] + perm_ids } }
    expect(response).to redirect_to(roles_path)
    role = Role.find_by!(organization_id: org.id, name: "Contractor")
    expect(role.permission_keys).to contain_exactly("projects.view", "tasks.view")
    expect(role).not_to be_system
  end

  it "prevents editing system roles" do
    patch role_path(Role.system("viewer")), params: { role: { name: "Hacked" } }
    expect(response).to have_http_status(:forbidden)
    expect(Role.system("viewer").name).to eq("Viewer")
  end

  it "applies permission changes to members immediately" do
    role = Role.create!(name: "Limited", organization: org)
    member = in_tenant(org) { create(:membership, organization: org, role: role) }
    expect(member.permission?("projects.view")).to be false
    patch role_path(role), params: { role: { name: "Limited", permission_ids: [ Permission.find_by!(key: "projects.view").id.to_s ] } }
    expect(Tenant.unscoped { Membership.find(member.id) }.permission?("projects.view")).to be true
  end

  it "won't delete a role that is still assigned" do
    role = Role.create!(name: "In use", organization: org)
    in_tenant(org) { create(:membership, organization: org, role: role) }
    delete role_path(role)
    expect(Role.exists?(role.id)).to be true
  end
end
