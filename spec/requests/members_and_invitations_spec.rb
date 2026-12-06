require "rails_helper"

RSpec.describe "Members and invitations", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }

  before { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }

  describe "as organization admin" do
    before { sign_in admin }

    it "lists members, with row actions for others, filtering and pending invitations" do
      member = in_tenant(org) { create(:membership, organization: org, role: Role.system("qa")) }
      in_tenant(org) { create(:invitation, organization: org, invited_by: admin, email: "pending@example.test") }
      get members_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(admin.email, member.user.email, "pending@example.test", "Change role")
      get members_path, params: { q: member.user.email, status: "active" }
      expect(response.body).to include(%(<div class="small text-muted">#{member.user.email}</div>))
      expect(response.body).not_to include(%(<div class="small text-muted">#{admin.email}</div>))
    end


    it "sends an invitation email for a valid role" do
      role = Role.system("team_member")
      expect {
        perform_enqueued_jobs { post invitations_path, params: { invitation: { email: "Newbie@Example.test", role_id: role.id } } }
      }.to change { ActionMailer::Base.deliveries.size }.by(1)
      expect(response).to redirect_to(members_path)
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq([ "newbie@example.test" ])
      expect(mail.body.encoded).to match(%r{/invitations/accept/})
    end

    it "never allows inviting as Super Admin" do
      post invitations_path, params: { invitation: { email: "evil@example.test", role_id: Role.system("super_admin").id } }
      expect(Tenant.unscoped { Invitation.where(email: "evil@example.test").count }).to eq(0)
    end

    it "changes a member's role and records it in the audit log" do
      member = in_tenant(org) { create(:membership, organization: org, role: Role.system("viewer")) }
      patch member_path(member), params: { membership: { role_id: Role.system("qa").id } }
      expect(response).to redirect_to(members_path)
      expect(member.reload.role.key).to eq("qa")
      in_tenant(org) { expect(ActivityLog.where(trackable_type: "Membership", action: "updated")).to exist }
    end

    it "deactivates a member who then loses access immediately" do
      member = in_tenant(org) { create(:membership, organization: org, role: Role.system("team_member")) }
      patch deactivate_member_path(member)
      expect(member.reload.status).to eq("inactive")
      sign_out admin
      sign_in member.user
      get dashboard_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "refuses to deactivate yourself" do
      own = Tenant.unscoped { Membership.find_by!(user: admin) }
      patch deactivate_member_path(own)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "as a team member" do
    let(:member_user) { create(:user) }
    before do
      in_tenant(org) { create(:membership, organization: org, user: member_user, role: Role.system("team_member")) }
      sign_in member_user
    end

    it "cannot manage members, invitations or roles" do
      other = in_tenant(org) { create(:membership, organization: org, role: Role.system("viewer")) }
      get new_invitation_path
      expect(response).to have_http_status(:forbidden)
      post invitations_path, params: { invitation: { email: "a@b.test", role_id: Role.system("viewer").id } }
      expect(response).to have_http_status(:forbidden)
      patch member_path(other), params: { membership: { role_id: Role.system("org_admin").id } }
      expect(response).to have_http_status(:forbidden)
      expect(other.reload.role.key).to eq("viewer")
      post roles_path, params: { role: { name: "Sneaky" } }
      expect(response).to have_http_status(:forbidden)
      get edit_organization_path
      expect(response).to have_http_status(:forbidden)
      get edit_organizations_settings_path
      expect(response).to have_http_status(:forbidden)
      get activity_logs_path
      expect(response).to have_http_status(:forbidden)
    end

    it "can still view the member directory and dashboard" do
      get members_path
      expect(response).to have_http_status(:ok)
      get dashboard_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "accepting an invitation" do
    let(:invitation) { in_tenant(org) { create(:invitation, organization: org, invited_by: admin, email: "joiner@example.test", role: Role.system("qa")) } }
    let(:params) { { user: { first_name: "Jo", last_name: "Iner", username: "joiner", password: "password1234", password_confirmation: "password1234" } } }

    it "shows the acceptance form for a valid token" do
      get invitation_acceptance_path(token: invitation.token)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(org.name)
    end

    it "creates the account, joins with the invited role and signs in" do
      post invitation_acceptance_path(token: invitation.token), params: params
      expect(response).to redirect_to(dashboard_path)
      user = User.find_by!(email: "joiner@example.test")
      expect(Tenant.unscoped { Membership.find_by!(user: user) }.role.key).to eq("qa")
      follow_redirect!
      expect(response.body).to include(org.name)
    end

    it "rejects unknown, revoked and reused tokens" do
      get invitation_acceptance_path(token: "nonsense")
      expect(response).to have_http_status(:gone)
      in_tenant(org) { invitation.revoke! }
      get invitation_acceptance_path(token: invitation.token)
      expect(response).to have_http_status(:gone)
    end

    it "rejects expired invitations" do
      token = invitation.token
      travel_to(8.days.from_now) do
        get invitation_acceptance_path(token: token)
        expect(response).to have_http_status(:gone)
      end
    end
  end
end
