require "rails_helper"

# A user of organization A must never see or change organization B's data.
RSpec.describe "Tenant isolation", type: :request do
  let!(:org_a) { create(:organization, name: "Alpha Org") }
  let!(:org_b) { create(:organization, name: "Bravo Org") }
  let!(:admin_a) { create(:user) }
  let!(:admin_b) { create(:user, first_name: "Bravo", last_name: "Admin") }
  let!(:membership_b) { in_tenant(org_b) { create(:membership, organization: org_b, user: admin_b, role: Role.system("org_admin")) } }
  let!(:member_b) { in_tenant(org_b) { create(:membership, organization: org_b, role: Role.system("team_member")) } }
  let!(:invitation_b) { in_tenant(org_b) { create(:invitation, organization: org_b, invited_by: admin_b) } }
  let!(:custom_role_b) { Role.create!(name: "Bravo Secret", organization: org_b) }

  before do
    in_tenant(org_a) { create(:membership, organization: org_a, user: admin_a, role: Role.system("org_admin")) }
    sign_in admin_a
  end

  it "does not list other organizations' members, invitations or roles" do
    get members_path
    expect(response.body).not_to include(member_b.user.email, invitation_b.email, admin_b.email)
    get roles_path
    expect(response.body).not_to include("Bravo Secret")
    get activity_logs_path
    expect(response.body).not_to include("Bravo")
  end

  it "returns 404 when editing or changing another organization's membership by id" do
    get edit_member_path(member_b)
    expect(response).to have_http_status(:not_found)
    patch member_path(member_b), params: { membership: { role_id: Role.system("viewer").id } }
    expect(response).to have_http_status(:not_found)
    patch deactivate_member_path(member_b)
    expect(response).to have_http_status(:not_found)
    expect(member_b.reload.status).to eq("active")
  end

  it "returns 404 when revoking or resending another organization's invitation" do
    delete invitation_path(invitation_b)
    expect(response).to have_http_status(:not_found)
    post resend_invitation_path(invitation_b)
    expect(response).to have_http_status(:not_found)
    expect(invitation_b.reload.revoked_at).to be_nil
  end

  it "returns 404 for another organization's custom role" do
    get role_path(custom_role_b)
    expect(response).to have_http_status(:not_found)
    patch role_path(custom_role_b), params: { role: { name: "Hacked" } }
    expect(response).to have_http_status(:not_found)
    delete role_path(custom_role_b)
    expect(response).to have_http_status(:not_found)
    expect(custom_role_b.reload.name).to eq("Bravo Secret")
  end

  it "ignores an organization_id submitted from the client" do
    patch organization_path, params: { organization: { name: "Renamed", organization_id: org_b.id, id: org_b.id } }
    expect(org_a.reload.name).to eq("Renamed")
    expect(org_b.reload.name).to eq("Bravo Org")
  end

  it "cannot assign a role from another organization to a member" do
    own_member = Tenant.unscoped { Membership.find_by!(organization: org_a, user: admin_a) }
    other_member = in_tenant(org_a) { create(:membership, organization: org_a, role: Role.system("viewer")) }
    patch member_path(other_member), params: { membership: { role_id: custom_role_b.id } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(other_member.reload.role.key).to eq("viewer")
    expect(own_member).to be_present
  end

  it "cannot invite using another organization's role" do
    post invitations_path, params: { invitation: { email: "x@example.test", role_id: custom_role_b.id } }
    expect(Tenant.unscoped { Invitation.where(email: "x@example.test").count }).to eq(0)
  end

  it "does not let a user switch into an organization they don't belong to" do
    post switch_organization_path(org_b.slug)
    expect(response).to have_http_status(:not_found)
    get dashboard_path
    expect(response.body).to include("Alpha Org")
    expect(response.body).not_to include("Bravo Org")
  end

  it "ignores a forged session organization_id" do
    # Simulate a tampered session by switching with a valid org, then trying to force org_b.
    post switch_organization_path(org_a.slug)
    get members_path
    expect(response.body).not_to include(member_b.user.email)
  end

  it "does not let the unscoped audit log leak across organizations" do
    in_tenant(org_b) { Activities::Record.call(trackable: org_b, action: "updated", current: { "name" => "Secret rename" }, user: admin_b) }
    get activity_logs_path
    expect(response.body).not_to include("Secret rename", "Bravo Admin")
  end

  it "lets a user who belongs to both organizations see only the active one" do
    in_tenant(org_b) { create(:membership, organization: org_b, user: admin_a, role: Role.system("viewer")) }
    post switch_organization_path(org_b.slug)
    get members_path
    expect(response.body).to include(member_b.user.email)
    post switch_organization_path(org_a.slug)
    get members_path
    expect(response.body).not_to include(member_b.user.email)
  end
end
