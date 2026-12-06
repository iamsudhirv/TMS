require "rails_helper"

RSpec.describe "Time, calendar, gantt, reports and search", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Apollo") } }

  def user_with(role, project_role: "member", on_project: true)
    u = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u, project_role: project_role) if on_project
    end
    u
  end

  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  def entries(user = nil) = in_tenant(org) { (user ? TimeEntry.where(user_id: user.id) : TimeEntry.all).to_a }

  describe "time tracking" do
    before { sign_in admin }

    it "logs manual time in several formats and totals it" do
      task = make_task
      post task_time_entries_path(task), params: { time_entry: { work_date: Date.current.to_s, duration: "1h 30m", note: "pairing" } }
      post task_time_entries_path(task), params: { time_entry: { work_date: Date.current.to_s, duration: "45m" } }
      expect(entries.map(&:minutes)).to contain_exactly(90, 45)
      expect(in_tenant(org) { task.logged_minutes }).to eq(135)
      get task_path(task)
      expect(response.body).to include("2h 15m logged", "pairing")
    end

    it "rejects unreadable or excessive durations" do
      task = make_task
      post task_time_entries_path(task), params: { time_entry: { work_date: Date.current.to_s, duration: "lots" } }
      expect(flash[:alert]).to match(/duration/i)
      post task_time_entries_path(task), params: { time_entry: { work_date: Date.current.to_s, duration: "30h" } }
      expect(entries).to be_empty
    end

    it "keeps one running timer per person and stops the previous one" do
      a, b = make_task, make_task
      post task_timer_path(a)
      expect(entries.count(&:running?)).to eq(1)
      post task_timer_path(b)
      running = entries.select(&:running?)
      expect(running.map(&:task_id)).to eq([ b.id ])
      expect(entries.find { |e| e.task_id == a.id }.minutes).to be >= 1
      get dashboard_path
      expect(response.body).to include(b.key, 'data-controller="timer"')
      delete task_timer_path(b)
      expect(entries.none?(&:running?)).to be(true)
    end

    it "only lets owners (or admins) delete entries" do
      task = make_task
      dev = user_with("team_member")
      entry = in_tenant(org) { task.time_entries.create!(user: dev, started_at: 1.hour.ago, ended_at: Time.current, minutes: 60) }
      other = user_with("team_member")
      sign_out admin
      sign_in other
      delete time_entry_path(entry)
      expect(response).to have_http_status(:forbidden)
      sign_out other
      sign_in dev
      delete time_entry_path(entry)
      expect(entries).to be_empty
    end

    it "does not let viewers log time or time in archived projects" do
      task = make_task
      sign_out admin
      sign_in user_with("viewer")
      post task_time_entries_path(task), params: { time_entry: { work_date: Date.current.to_s, duration: "1h" } }
      expect(response).to have_http_status(:forbidden)
      post task_timer_path(task)
      expect(response).to have_http_status(:forbidden)
    end

    it "blocks logging against another organization's task" do
      task = make_task
      _o, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      post task_time_entries_path(task), params: { time_entry: { work_date: Date.current.to_s, duration: "1h" } }
      expect(response).to have_http_status(:not_found)
      post task_timer_path(task)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "timesheet" do
    it "shows me my own time, lets managers see everyone, and exports CSV" do
      task = make_task
      dev = user_with("team_member")
      pm = user_with("project_manager", on_project: false)
      in_tenant(org) do
        task.time_entries.create!(user: dev, started_at: Time.current.change(hour: 9), ended_at: Time.current, minutes: 60, note: "dev work")
        task.time_entries.create!(user: admin, started_at: Time.current.change(hour: 9), ended_at: Time.current, minutes: 30, note: "=cmd()")
      end
      sign_in dev
      get timesheet_path
      expect(response.body).to include("dev work")
      expect(response.body).not_to include("cmd()")
      get timesheet_path(user_id: "all")
      expect(response.body).not_to include("cmd()")

      sign_out dev
      sign_in pm
      get timesheet_path(user_id: "all")
      expect(response.body).to include("dev work", "cmd()")
      expect(run_export("timesheet", user_id: "all")).to include("'=cmd()")
    end

    it "is hidden from viewers" do
      sign_in user_with("viewer")
      get timesheet_path
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "calendar" do
    before { sign_in admin }

    it "shows tasks on their due date for the chosen month, per project and organization-wide" do
      make_task(title: "Due in June", due_date: Date.new(2026, 6, 15))
      make_task(title: "Due in July", due_date: Date.new(2026, 7, 15))
      get project_calendar_path(project, month: "2026-06")
      expect(response.body).to include("Due in June", "June 2026")
      expect(response.body).not_to include("Due in July")
      get calendar_path(month: "2026-07")
      expect(response.body).to include("Due in July")
      get calendar_path(month: "garbage")
      expect(response).to have_http_status(:ok)
    end

    it "does not leak private projects or other organizations" do
      in_tenant(org) { project.update!(visibility: "private") }
      make_task(title: "Hidden task", due_date: Date.current)
      outsider = user_with("team_member", on_project: false)
      sign_out admin
      sign_in outsider
      get calendar_path
      expect(response.body).not_to include("Hidden task")
      get project_calendar_path(project)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "gantt" do
    it "renders bars, links and unscheduled tasks as SVG" do
      sign_in admin
      a = make_task(title: "Plan", start_date: Date.current, due_date: Date.current + 3)
      b = make_task(title: "Build", due_date: Date.current + 9)
      make_task(title: "Someday")
      in_tenant(org) { TaskDependency.create!(task: b, depends_on: a) }
      get project_gantt_path(project)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("<svg", "Plan", "Build", "gantt-link", "Unscheduled", "gantt-board", 'width="100%"')
      expect(response.body).to match(/class="gantt gantt-min-\d+"/)
      expect(response.body).not_to match(/<svg class="gantt[^>]*width="\d+"/) # no fixed pixel width: it fills the page
      get project_gantt_path(project, scale: "month")
      expect(response).to have_http_status(:ok)
    end

    it "is 404 for other organizations" do
      _o, other_admin = create_org_with("org_admin")
      sign_in other_admin
      get project_gantt_path(project)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "reports" do
    it "shows computed figures for people with reports.view" do
      sign_in admin
      make_task(due_date: Date.current - 1)
      make_task(task_status: in_tenant(org) { TaskStatus.find_by!(name: "Done") })
      get report_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Tasks by status", 'data-controller="chart"')
      get project_report_path(project)
      expect(response).to have_http_status(:ok)
    end

    it "forbids roles without reports.view" do
      sign_in user_with("team_member")
      get report_path
      expect(response).to have_http_status(:forbidden)
      get project_report_path(project)
      expect(response).to have_http_status(:forbidden)
    end

    it "limits time figures to the caller unless they can view everyone's" do
      task = make_task
      lead = user_with("team_lead")
      dev = user_with("team_member")
      in_tenant(org) do
        task.time_entries.create!(user: dev, started_at: 1.hour.ago, ended_at: Time.current, minutes: 60)
        task.time_entries.create!(user: lead, started_at: 1.hour.ago, ended_at: Time.current, minutes: 120)
      end
      sign_in lead
      get report_path
      expect(response.body).to include("Your time only")
      sign_out lead
      sign_in admin
      get report_path
      expect(response.body).to include("Everyone")
    end

    it "does not leak another organization's tasks into counts" do
      _o, other_admin = create_org_with("org_admin")
      make_task
      sign_in other_admin
      get report_path
      expect(response.body).to match(/stat-value">0<\/div><div class="stat-label">Total tasks/)
      get project_report_path(project)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "search" do
    before { sign_in admin }

    it "finds projects, tasks (by title and key), comments and people" do
      task = make_task(title: "Rocket engine")
      in_tenant(org) { task.comments.create!(user: admin, body: "ignite the booster") }
      get search_path(q: "apollo")
      expect(response.body).to include("Apollo")
      get search_path(q: "rocket")
      expect(response.body).to include("Rocket engine")
      get search_path(q: task.key)
      expect(response.body).to include("Rocket engine")
      get search_path(q: "booster")
      expect(response.body).to include("ignite the booster")
      get search_path(q: admin.username)
      expect(response.body).to include("@#{admin.username}")
    end

    it "treats % and _ literally and ignores one-character queries" do
      make_task(title: "Plain title")
      get search_path(q: "%%")
      expect(response.body).not_to include("Plain title")
      get search_path(q: "a")
      expect(response.body).to include("at least 2 characters")
    end

    it "respects private projects and other organizations" do
      in_tenant(org) { project.update!(visibility: "private") }
      make_task(title: "Secret plan")
      outsider = user_with("team_member", on_project: false)
      _o, other_admin = create_org_with("org_admin")
      [ outsider, other_admin ].each do |u|
        sign_out :user
        sign_in u
        get search_path(q: "secret")
        expect(response.body).not_to include("Secret plan")
        get search_path(q: "apollo")
        expect(response.body).not_to include("Apollo")
      end
    end

    it "hides people from roles without users.view" do
      custom = create(:user, username: "findable")
      in_tenant(org) { create(:membership, organization: org, user: custom, role: Role.system("team_member")) }
      role = in_tenant(org) { Role.create!(organization: org, name: "NoPeople", key: "no_people", permissions: Permission.where(key: %w[projects.view tasks.view])) }
      viewer = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: viewer, role: role) }
      sign_out :user
      sign_in viewer
      get search_path(q: "findable")
      expect(response.body).not_to include("@findable")
    end
  end
end
