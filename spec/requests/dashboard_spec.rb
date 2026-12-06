require "rails_helper"

RSpec.describe "Dashboard / MIS", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Apollo", code: "APO", status: "active") } }

  before { in_tenant(org) { TaskStatus.ensure_defaults! } }

  def status(name) = in_tenant(org) { TaskStatus.find_by!(name: name) }

  def make(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  def user_with(role)
    u = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u)
    end
    u
  end

  def overview(user = admin)
    in_tenant(org) do
      context = PolicyContext.new(user, Membership.find_by!(user_id: user.id))
      Dashboard::Overview.call(tasks: TaskPolicy::Scope.new(context, Task).resolve, projects: ProjectPolicy::Scope.new(context, Project).resolve,
                               entries: TimeEntryPolicy::Scope.new(context, TimeEntry).resolve, user: user)
    end
  end

  describe Dashboard::Overview do
    let!(:dev) { user_with("team_member") }

    before do
      done_late = make(due_date: Date.current - 5, task_status: status("Done"))
      in_tenant(org) { done_late.update_columns(completed_at: 2.days.ago, created_at: 6.days.ago) } # finished after its due date
      done_on_time = make(due_date: Date.current + 3, task_status: status("Done"))
      in_tenant(org) { done_on_time.update_columns(completed_at: 1.day.ago, created_at: 3.days.ago) }
      overdue = make(due_date: Date.current - 20, task_status: status("In Progress"))
      make(due_date: Date.current + 2)
      make
      in_tenant(org) do
        overdue.assignees << dev
        TimeEntry.create!(task: overdue, user: dev, started_at: 1.hour.ago, ended_at: Time.current, minutes: 90)
      end
    end

    it "computes KPIs from real records" do
      k = overview[:kpis]
      expect(k).to include(open: 3, overdue: 1, overdue_share: 33, active_projects: 1)
      expect(k[:on_time_rate]).to eq(50) # one of two recent completions met its due date
      expect(k[:cycle_days]).to be_within(0.3).of(3.0) # (4 days + 2 days) / 2
      expect(k[:hours_this_week]).to be >= 0
    end

    it "builds ageing buckets, workload, project health and team rows" do
      o = overview
      expect(o[:aging].to_h { |b| [ b[:label], b[:value] ] }).to include("15–30 days" => 1, "1–7 days" => 0)
      expect(o[:workload].first).to include(value: 1)
      row = o[:project_health].first
      expect(row).to include(total: 5, done: 2, overdue: 1)
      expect(row[:health]).to eq("at_risk").or eq("delayed")
      expect(o[:team].first).to include(open: 1, overdue: 1)
      expect(o[:attention].map(&:key)).to eq([ in_tenant(org) { Task.overdue.first.key } ])
      expect(o[:upcoming].size).to eq(1) # finished tasks are not "upcoming"
    end

    it "labels project health sensibly" do
      clean = in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Clean", code: "CLN") }
      in_tenant(org) { create(:task, organization: org, project: clean, task_status: status("Done")) }
      in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Empty", code: "EMP") }
      health = overview[:project_health].to_h { |r| [ r[:project].code, r[:health] ] }
      expect(health["CLN"]).to eq("done")
      expect(health["EMP"]).to eq("empty")
    end

    it "only counts what the person may see" do
      outsider_project = in_tenant(org) { create(:project, organization: org, project_manager: admin, visibility: "private", name: "Secret", code: "SEC") }
      in_tenant(org) { create(:task, organization: org, project: outsider_project) }
      member = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: member, role: Role.system("team_member")) }
      expect(overview(member)[:kpis][:open]).to eq(3) # sees the organization-visible project, not the private one
      expect(overview(admin)[:kpis][:open]).to eq(4)
    end
  end

  describe "the page" do
    before { sign_in admin }

    it "renders KPIs, charts, tables and readable activity" do
      task = make(title: "Fix login", due_date: Date.current - 3)
      in_tenant(org) { task.pull_requests.create!(url: "https://github.com/a/b/pull/1", added_by: admin) }
      Activities::Record.call(trackable: task, action: "pull_request_added", current: { url: "x" }, user: admin)
      get dashboard_path
      body = response.body
      expect(response).to have_http_status(:ok)
      expect(body).to include("Open tasks", "Overdue", "Done this week", "Avg. days to complete", "Hours this week", "Active projects", "My work",
                              "Tasks by status", "Throughput", "Workload", "Overdue ageing", "Hours logged", "Project health", "Team performance",
                              "Upcoming deadlines", "Needs attention", "Recent activity", "Export MIS report", 'data-controller="chart"')
      expect(body).to include("APO-1 Fix login", "linked a pull request to")
      expect(body).not_to include("pull request added task")
    end

    it "shows friendly empty states for a brand-new organization" do
      _org, new_admin = create_org_with("org_admin")
      sign_out admin
      sign_in new_admin
      get dashboard_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("No open projects", "Nothing is overdue", "Nothing due this week")
    end

    it "exports the MIS report as CSV for people who can view reports" do
      make(title: "=cmd()", due_date: Date.current - 2)
      body = run_export("mis")
      expect(response.media_type).to eq("text/csv")
      expect(body).to include("Tasku MIS report", "Project health", "Team performance", "Apollo", "'=cmd()")
    end

    it "hides the team table and export from roles without reports.view" do
      dev = user_with("team_member")
      sign_out admin
      sign_in dev
      get dashboard_path
      expect(response.body).not_to include("Team performance", "Export MIS report")
      post exports_path, params: { kind: "mis" }
      expect(response).to have_http_status(:forbidden)
    end

    it "never leaks another organization's numbers" do
      make
      _o, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      get dashboard_path
      expect(response.body).not_to include("Apollo")
      expect(response.body).to match(/kpi-label">Open tasks<\/div><div class="kpi-value">0</)
    end
  end
end
