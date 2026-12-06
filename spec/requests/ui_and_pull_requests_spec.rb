require "rails_helper"

RSpec.describe "Home page, pull requests, pagination and task keys", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "ABC") } }

  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  def user_with(role, on_project: true)
    u = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u) if on_project
    end
    u
  end

  describe "public home page" do
    it "is served to anonymous visitors with an animated grid background and real content" do
      get root_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("landing-bg", "Pull request links", "Kanban board", "FAQ", new_registration_path)
      expect(response.body).not_to match(/\sstyle="/)
    end

    it "sends signed-in people to their dashboard at the same URL" do
      sign_in admin
      get dashboard_path
      expect(response.body).to include("Welcome, #{admin.first_name}")
      expect(response.body).to include("app-footer")
    end
  end

  describe "pull requests" do
    before { sign_in admin }

    it "links several pull requests to a task, labels them by provider and removes them" do
      task = make_task
      [ "https://github.com/acme/web/pull/42", "https://gitlab.com/acme/api/-/merge_requests/7", "https://bitbucket.org/acme/app/pull-requests/3", "https://git.example.org/x/y/pulls/9" ].each do |url|
        post task_pull_requests_path(task), params: { pull_request: { url: url } }
      end
      post task_pull_requests_path(task), params: { pull_request: { url: "https://github.com/acme/web/pull/43", title: "Fix login" } }
      prs = in_tenant(org) { task.pull_requests.oldest_first.to_a }
      expect(prs.map(&:provider)).to eq(%w[github gitlab bitbucket other github])
      expect(prs.first.label).to eq("acme/web#42")
      expect(prs.second.label).to eq("api!7")
      expect(prs.last.label).to eq("Fix login")

      get task_path(task)
      expect(response.body).to include("acme/web#42", "api!7", "Pull requests", 'rel="noopener noreferrer nofollow"', 'target="_blank"')

      delete pull_request_path(prs.first)
      expect(in_tenant(org) { task.pull_requests.count }).to eq(4)
      get activity_logs_path(type: "Task")
      expect(response).to have_http_status(:ok)
    end

    it "rejects unsafe, malformed and duplicate links" do
      task = make_task
      [ "javascript:alert(1)", "data:text/html,hi", "ftp://x.test/a", "https://user:pw@github.com/a/b/pull/1", "not a url", "" ].each do |url|
        post task_pull_requests_path(task), params: { pull_request: { url: url } }
        expect(flash[:alert]).to be_present, "expected #{url.inspect} to be rejected"
      end
      post task_pull_requests_path(task), params: { pull_request: { url: "https://github.com/a/b/pull/1" } }
      post task_pull_requests_path(task), params: { pull_request: { url: "https://github.com/a/b/pull/1" } }
      expect(flash[:alert]).to match(/already linked/)
      expect(in_tenant(org) { task.pull_requests.count }).to eq(1)
    end

    it "caps the number of links per task" do
      task = make_task
      PullRequest::MAX_PER_TASK.times { |i| in_tenant(org) { task.pull_requests.create!(url: "https://github.com/a/b/pull/#{i}", added_by: admin) } }
      post task_pull_requests_path(task), params: { pull_request: { url: "https://github.com/a/b/pull/999" } }
      expect(flash[:alert]).to match(/at most/)
    end

    it "lets an assigned developer add links but not strangers, viewers or other organizations" do
      task = make_task
      dev = user_with("team_member")
      other_dev = user_with("team_member")
      viewer = user_with("viewer")
      in_tenant(org) { task.assignees << dev }
      sign_out admin
      sign_in dev
      post task_pull_requests_path(task), params: { pull_request: { url: "https://github.com/a/b/pull/5" } }
      expect(in_tenant(org) { task.pull_requests.count }).to eq(1)
      pr = in_tenant(org) { task.pull_requests.first }
      [ other_dev, viewer ].each do |u|
        sign_out :user
        sign_in u
        post task_pull_requests_path(task), params: { pull_request: { url: "https://github.com/a/b/pull/6" } }
        expect(response).to have_http_status(:forbidden)
        delete pull_request_path(pr)
        expect(response).to have_http_status(:forbidden)
      end
      _o, outsider = create_org_with("org_admin")
      sign_out :user
      sign_in outsider
      post task_pull_requests_path(task), params: { pull_request: { url: "https://github.com/a/b/pull/7" } }
      expect(response).to have_http_status(:not_found)
      delete pull_request_path(pr)
      expect(response).to have_http_status(:not_found)
    end

    it "shows PR counts on board cards and in the CSV export" do
      task = make_task(title: "Has PRs")
      in_tenant(org) { 2.times { |i| task.pull_requests.create!(url: "https://github.com/a/b/pull/#{i + 1}", added_by: admin) } }
      get project_board_path(project)
      expect(response.body).to include("2 pull requests")
      expect(run_export("tasks", project_id: project.id)).to include("https://github.com/a/b/pull/1; https://github.com/a/b/pull/2")
    end
  end

  describe "task keys instead of giant selects" do
    before { sign_in admin }

    it "sets and clears a parent by key and rejects unknown keys" do
      parent = make_task
      post project_tasks_path(project), params: { task: { title: "Child", parent_key: "ABC-#{parent.number}" } }
      child = Tenant.unscoped { Task.find_by!(title: "Child") }
      expect(child.parent_id).to eq(parent.id)
      patch task_path(child), params: { task: { parent_key: "" } }
      expect(child.reload.parent_id).to be_nil
      patch task_path(child), params: { task: { parent_key: parent.number.to_s } }
      expect(child.reload.parent_id).to eq(parent.id)
      patch task_path(child), params: { task: { parent_key: "ABC-9999" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("was not found in this project")
      patch task_path(child), params: { task: { parent_key: "XYZ-#{parent.number}" } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "does not resolve keys across projects" do
      other = in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "OTH") }
      foreign = in_tenant(org) { create(:task, organization: org, project: other) }
      post project_tasks_path(project), params: { task: { title: "Wrong parent", parent_key: foreign.number.to_s.then { |n| "ABC-#{n}" } } }
      created = Tenant.unscoped { Task.find_by(title: "Wrong parent") }
      expect(created&.parent_id).not_to eq(foreign.id)
    end

    it "adds dependencies by key and explains unknown ones" do
      a, b = make_task, make_task
      post task_dependencies_path(a), params: { task_dependency: { depends_on_key: "abc-#{b.number}" } }
      expect(in_tenant(org) { a.reload.blocked? }).to be(true)
      post task_dependencies_path(a), params: { task_dependency: { depends_on_key: "ABC-777" } }
      expect(flash[:alert]).to match(/No task/)
      post task_dependencies_path(a), params: { task_dependency: { depends_on_key: "OTH-#{b.number}" } }
      expect(flash[:alert]).to match(/No task/)
    end
  end

  describe "pagination of long lists" do
    before { sign_in admin }

    it "paginates comments and subtasks on a busy task" do
      task = make_task
      in_tenant(org) do
        20.times { |i| task.comments.create!(user: admin, body: "comment number #{i}") }
        18.times { |i| create(:task, organization: org, project: project, parent: task, title: "sub #{i}") }
      end
      get task_path(task)
      expect(response.body.scan("comment number").size).to eq(15)
      expect(response.body).to include("comments_page=2", "subtasks_page=2")
      get task_path(task, comments_page: 2)
      expect(response.body.scan("comment number").size).to eq(5)
    end

    it "paginates project members, the gantt and the timesheet" do
      in_tenant(org) { 25.times { project.project_memberships.create!(user: user_with("team_member", on_project: false)) } }
      get project_members_path(project)
      expect(response.body).to include("Page 1 of 2")
      3.times { make_task(start_date: Date.current, due_date: Date.current + 2) }
      get project_gantt_path(project)
      expect(response).to have_http_status(:ok)
      task = make_task
      in_tenant(org) { 55.times { |i| task.time_entries.create!(user: admin, started_at: Time.current.beginning_of_week + 9.hours, ended_at: Time.current.beginning_of_week + 9.hours + 10.minutes, minutes: 10) } }
      get timesheet_path
      expect(response.body).to include("Page 1 of 2", "9h 10m")
    end

    it "paginates pending invitations" do
      in_tenant(org) { 12.times { |i| Invitation.create!(organization: org, invited_by: admin, role: Role.system("team_member"), email: "inv#{i}@example.test") } }
      get members_path
      expect(response.body).to include("invites_page=2")
    end
  end

  describe "colourful UI" do
    before { sign_in admin }

    it "colours calendar chips by status and shows the task count on the Tasks tab" do
      make_task(title: "Due today", due_date: Date.current)
      get project_calendar_path(project)
      expect(response.body).to include("status-slate", "priority-medium", "calendar-legend")
      get project_tasks_path(project)
      expect(response.body).to include('class="tab-count">1<')
    end

    it "renders colour-coded sidebar icons" do
      get dashboard_path
      expect(response.body).to include("nav-icon tone-")
    end
  end
end
