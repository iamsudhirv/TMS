require "rails_helper"

RSpec.describe "Projects", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let(:valid) { { name: "Apollo", code: "apo", project_manager_id: admin.id, priority: "high", status: "active", tag_list: "a, b", category_name: "Internal" } }

  before { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }

  def user_with(role, org: self.org)
    u = create(:user)
    in_tenant(org) { create(:membership, organization: org, user: u, role: Role.system(role)) }
    u
  end

  describe "as admin" do
    before { sign_in admin }

    it "creates, shows, edits, lists and archives a project" do
      post projects_path, params: { project: valid }
      project = Tenant.unscoped { Project.find_by!(code: "APO") }
      expect(response).to redirect_to(project_path(project))
      expect(project.organization_id).to eq(org.id)

      get project_path(project)
      expect(response.body).to include("Apollo")
      get projects_path
      expect(response.body).to include("Apollo", "#a")
      get edit_project_path(project)
      expect(response).to have_http_status(:ok)
      get activity_project_path(project)
      expect(response).to have_http_status(:ok)

      patch project_path(project), params: { project: { name: "Apollo 2", completion_percentage: 40 } }
      expect(project.reload).to have_attributes(name: "Apollo 2", completion_percentage: 40)

      patch archive_project_path(project)
      expect(project.reload).to be_archived
      get projects_path
      expect(response.body).not_to include(%(href="#{project_path(project)}"))
      get projects_path, params: { status: "archived" }
      expect(response.body).to include(%(href="#{project_path(project)}"))
      patch unarchive_project_path(project)
      expect(project.reload.status).to eq("active")
    end

    it "shows validation errors" do
      post projects_path, params: { project: valid.merge(name: "", code: "1") }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "cannot set status to archived through the form" do
      post projects_path, params: { project: valid.merge(status: "archived") }
      expect(Tenant.unscoped { Project.find_by!(code: "APO") }.status).to eq("planning")
    end

    it "ignores a submitted organization_id" do
      other = create(:organization)
      post projects_path, params: { project: valid.merge(organization_id: other.id) }
      expect(Tenant.unscoped { Project.find_by!(code: "APO") }.organization_id).to eq(org.id)
    end

    it "rejects a project manager from another organization" do
      outsider = create(:user)
      post projects_path, params: { project: valid.merge(project_manager_id: outsider.id) }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "deletes projects" do
      project = in_tenant(org) { create(:project, organization: org) }
      expect { delete project_path(project) }.to change { Tenant.unscoped { Project.count } }.by(-1)
    end

    it "manages project members" do
      project = in_tenant(org) { create(:project, organization: org) }
      dev = user_with("team_member")
      post project_members_path(project), params: { project_membership: { user_id: dev.id, project_role: "qa" } }
      membership = Tenant.unscoped { ProjectMembership.find_by!(project_id: project.id, user_id: dev.id) }
      expect(membership.project_role).to eq("qa")
      get project_members_path(project)
      expect(response.body).to include(dev.full_name)
      patch project_member_path(project, membership), params: { project_membership: { project_role: "lead" } }
      expect(membership.reload.project_role).to eq("lead")
      delete project_member_path(project, membership)
      expect(Tenant.unscoped { ProjectMembership.exists?(membership.id) }).to be false
    end

    it "won't add someone outside the organization or remove the manager" do
      project = in_tenant(org) { create(:project, organization: org) }
      post project_members_path(project), params: { project_membership: { user_id: create(:user).id, project_role: "member" } }
      expect(flash[:alert]).to be_present
      mgr = Tenant.unscoped { ProjectMembership.find_by!(project_id: project.id, user_id: project.project_manager_id) }
      delete project_member_path(project, mgr)
      expect(Tenant.unscoped { ProjectMembership.exists?(mgr.id) }).to be true
    end

    it "shows project figures on the dashboard from real records" do
      in_tenant(org) { create(:project, organization: org, status: "active"); create(:project, organization: org, status: "completed") }
      get dashboard_path
      expect(response.body).to include("Active projects", "Project health", "of 2 total")
    end
  end

  describe "permissions" do
    let!(:project) { in_tenant(org) { create(:project, organization: org, name: "Visible") } }
    let!(:secret) { in_tenant(org) { create(:project, organization: org, name: "Secret", visibility: "private") } }

    it "lets a viewer see organization-visible projects but not change them" do
      sign_in user_with("viewer")
      get projects_path
      expect(response.body).to include("Visible")
      expect(response.body).not_to include("Secret")
      get new_project_path
      expect(response).to have_http_status(:forbidden)
      post projects_path, params: { project: valid }
      expect(response).to have_http_status(:forbidden)
      get edit_project_path(project)
      expect(response).to have_http_status(:forbidden)
      patch project_path(project), params: { project: { name: "x" } }
      expect(response).to have_http_status(:forbidden)
      delete project_path(project)
      expect(response).to have_http_status(:forbidden)
      post project_members_path(project), params: { project_membership: { user_id: admin.id, project_role: "member" } }
      expect(response).to have_http_status(:forbidden)
    end

    it "hides private projects from non-members (404) and shows them to members" do
      member = user_with("team_member")
      sign_in member
      get project_path(secret)
      expect(response).to have_http_status(:not_found)
      in_tenant(org) { secret.project_memberships.create!(user: member, project_role: "member") }
      get project_path(secret)
      expect(response).to have_http_status(:ok)
    end

    it "lets project managers manage only their own projects" do
      pm = user_with("project_manager")
      sign_in pm
      get project_path(secret)
      expect(response).to have_http_status(:ok) # PMs see all projects
      get edit_project_path(project)
      expect(response).to have_http_status(:forbidden)
      mine = in_tenant(org) { create(:project, organization: org, project_manager: pm) }
      get edit_project_path(mine)
      expect(response).to have_http_status(:ok)
      patch project_path(mine), params: { project: { name: "Renamed" } }
      expect(mine.reload.name).to eq("Renamed")
      delete project_path(mine)
      expect(response).to have_http_status(:forbidden)
      post projects_path, params: { project: valid.merge(project_manager_id: pm.id) }
      expect(response).to have_http_status(:found)
    end
  end

  describe "tenant isolation" do
    let!(:other_org) { create(:organization) }
    let!(:other_admin) { create(:user) }
    let!(:foreign) { in_tenant(other_org) { create(:membership, organization: other_org, user: other_admin, role: Role.system("org_admin")); create(:project, organization: other_org, name: "Foreign Project", project_manager: other_admin) } }

    before { sign_in admin }

    it "never lists or reveals another organization's projects" do
      get projects_path
      expect(response.body).not_to include("Foreign Project")
      get dashboard_path
      expect(response.body).not_to include("Foreign Project")
    end

    it "returns 404 for every project route of another organization" do
      get project_path(foreign); expect(response).to have_http_status(:not_found)
      get edit_project_path(foreign); expect(response).to have_http_status(:not_found)
      patch project_path(foreign), params: { project: { name: "Hacked" } }; expect(response).to have_http_status(:not_found)
      delete project_path(foreign); expect(response).to have_http_status(:not_found)
      patch archive_project_path(foreign); expect(response).to have_http_status(:not_found)
      get activity_project_path(foreign); expect(response).to have_http_status(:not_found)
      get project_members_path(foreign); expect(response).to have_http_status(:not_found)
      post project_members_path(foreign), params: { project_membership: { user_id: admin.id, project_role: "member" } }
      expect(response).to have_http_status(:not_found)
      expect(foreign.reload.name).to eq("Foreign Project")
      expect(Tenant.unscoped { ProjectMembership.where(project_id: foreign.id, user_id: admin.id) }).to be_empty
    end

    it "does not reuse another organization's project codes or categories" do
      post projects_path, params: { project: valid.merge(code: foreign.code) }
      expect(response).to redirect_to(%r{/projects/\d+})
      in_tenant(other_org) { ProjectCategory.create!(name: "Shared name") }
      post projects_path, params: { project: valid.merge(code: "ZZ", category_name: "Shared name") }
      cat = Tenant.unscoped { Project.find_by!(code: "ZZ").project_category }
      expect(cat.organization_id).to eq(org.id)
    end
  end
end
