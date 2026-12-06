require "rails_helper"

RSpec.describe "Sprints", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let!(:done_status) { in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.find_by!(category: "done") } }

  def make_sprint(attrs = {}) = in_tenant(org) { Sprint.create!({ organization: org, project: project, created_by: admin, name: "Sprint A", start_date: Date.current, end_date: Date.current + 13 }.merge(attrs)) }
  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }
  def sprint_of(task) = in_tenant(org) { task.reload.sprint_id }

  before { sign_in admin }

  describe "planning" do
    it "creates a sprint with a goal and dates, lists it, edits and deletes it (tasks go back to the backlog)" do
      post project_sprints_path(project), params: { sprint: { name: "Sprint 1", goal: "Ship checkout", start_date: Date.current, end_date: Date.current + 13 } }
      sprint = Tenant.unscoped { Sprint.find_by!(name: "Sprint 1") }
      expect(response).to redirect_to(sprint_path(sprint))
      expect(sprint).to be_planned

      get project_sprints_path(project)
      expect(response.body).to include("Sprint 1", "Ship checkout")
      patch sprint_path(sprint), params: { sprint: { name: "Sprint One" } }
      expect(sprint.reload.name).to eq("Sprint One")

      task = make_task(sprint: sprint)
      delete sprint_path(sprint)
      expect(Tenant.unscoped { Sprint.exists?(sprint.id) }).to be(false)
      expect(sprint_of(task)).to be_nil
    end

    it "rejects bad dates and duplicate names" do
      make_sprint(name: "Sprint 1")
      post project_sprints_path(project), params: { sprint: { name: "sprint 1", start_date: Date.current, end_date: Date.current + 1 } }
      expect(response).to have_http_status(:unprocessable_content)
      post project_sprints_path(project), params: { sprint: { name: "Other", start_date: Date.current + 5, end_date: Date.current } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "adds backlog tasks to a sprint and removes them again, subtasks following their parent" do
      sprint = make_sprint
      parent = make_task(title: "Parent")
      child = make_task(title: "Child", parent: parent)
      other = make_task(title: "Other")
      get sprint_path(sprint)
      expect(response.body).to include("Parent", "Backlog")
      post add_tasks_sprint_path(sprint), params: { task_ids: [ parent.id, other.id ] }
      expect(sprint_of(parent)).to eq(sprint.id)
      expect(sprint_of(child)).to eq(sprint.id)
      delete remove_task_sprint_path(sprint, task_id: parent.id)
      expect(sprint_of(parent)).to be_nil
      expect(sprint_of(child)).to be_nil
      expect(sprint_of(other)).to eq(sprint.id)
    end
  end

  describe "running a sprint" do
    it "allows only one active sprint per project" do
      first = make_sprint(name: "One")
      second = make_sprint(name: "Two")
      patch start_sprint_path(first)
      expect(first.reload).to be_active
      patch start_sprint_path(second)
      expect(flash[:alert]).to match(/already has an active sprint/)
      expect(second.reload).to be_planned
    end

    it "completes the sprint, moving unfinished work on and keeping finished work with it" do
      active = make_sprint(name: "Now", state: "active")
      next_sprint = make_sprint(name: "Next", start_date: Date.current + 14, end_date: Date.current + 27)
      finished = make_task(sprint: active, task_status: done_status)
      open_task = make_task(sprint: active)
      open_child = make_task(parent: open_task)
      patch complete_sprint_path(active), params: { move_to: next_sprint.id }
      expect(active.reload).to be_completed
      expect(sprint_of(finished)).to eq(active.id)
      expect(sprint_of(open_task)).to eq(next_sprint.id)
      expect(sprint_of(open_child)).to eq(next_sprint.id)
      expect(flash[:notice]).to include("1 unfinished task")
    end

    it "sends unfinished work to the backlog when asked, and refuses an unknown target" do
      active = make_sprint(state: "active")
      task = make_task(sprint: active)
      patch complete_sprint_path(active), params: { move_to: "999999" }
      expect(flash[:alert]).to be_present
      expect(active.reload).to be_active
      patch complete_sprint_path(active), params: { move_to: "backlog" }
      expect(sprint_of(task)).to be_nil
    end

    it "doesn't let tasks join a completed sprint" do
      done_sprint = make_sprint(state: "completed", completed_at: Time.current)
      task = make_task
      post add_tasks_sprint_path(done_sprint), params: { task_ids: [ task.id ] }
      expect(response).to have_http_status(:forbidden)
      expect(sprint_of(task)).to be_nil
    end

    it "draws a burndown from the sprint's tasks" do
      sprint = make_sprint(state: "active", start_date: Date.current - 3, end_date: Date.current + 3)
      make_task(sprint: sprint, task_status: done_status, completed_at: 1.day.ago)
      make_task(sprint: sprint)
      burndown = in_tenant(org) { Sprints::Burndown.call(sprint: sprint) }
      expect(burndown[:total]).to eq(2)
      expect(burndown[:ideal].first).to eq(2.0)
      expect(burndown[:ideal].last).to eq(0.0)
      expect(burndown[:actual].compact).to eq([ 2, 2, 1, 1 ])
      expect(burndown[:actual].last).to be_nil
      get sprint_path(sprint)
      expect(response.body).to include("Burndown", "Complete sprint")
    end
  end

  describe "tasks and sprints" do
    it "lets a task pick a sprint of its own project, filters by it, and refuses others' sprints" do
      sprint = make_sprint
      other_project = in_tenant(org) { create(:project, organization: org, project_manager: admin) }
      foreign = in_tenant(org) { Sprint.create!(organization: org, project: other_project, created_by: admin, name: "Elsewhere", start_date: Date.current, end_date: Date.current + 5) }
      post project_tasks_path(project), params: { task: { title: "Planned work", sprint_id: sprint.id } }
      task = Tenant.unscoped { Task.find_by!(title: "Planned work") }
      expect(task.sprint_id).to eq(sprint.id)
      make_task(title: "Backlog work")

      get project_tasks_path(project, sprint: sprint.id)
      expect(response.body).to include("Planned work")
      expect(response.body).not_to include("Backlog work")
      get project_tasks_path(project, sprint: "none")
      expect(response.body).to include("Backlog work")
      expect(response.body).not_to include("Planned work")

      patch task_path(task), params: { task: { sprint_id: foreign.id } }
      expect(sprint_of(task)).to eq(sprint.id)
      get task_path(task)
      expect(response.body).to include("task_sprint_id")
    end

    it "filters the board by sprint and mentions the active one" do
      sprint = make_sprint(state: "active")
      make_task(title: "In sprint", sprint: sprint)
      make_task(title: "In backlog")
      get project_board_path(project)
      expect(response.body).to include("Active sprint:", sprint.name)
      get project_board_path(project, sprint: sprint.id)
      expect(response.body).to include("In sprint")
      expect(response.body).not_to include("In backlog")
    end
  end

  describe "effort per sprint" do
    it "totals estimate and actual Dev + QA effort over every ticket in the sprint" do
      sprint = make_sprint(name: "Sprint 9")
      dev = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: dev, role: Role.system("team_member")); project.project_memberships.create!(user: dev, project_role: "member") }
      one = make_task(sprint: sprint, hours_required: 8, qa_hours_required: 3)
      two = make_task(sprint: sprint, hours_required: 4)
      make_task(hours_required: 99) # backlog: not counted
      in_tenant(org) do
        TimeEntry.create!(organization: org, task: one, user: dev, started_at: 40.days.ago, ended_at: 40.days.ago + 10.hours, minutes: 600, source: "manual")
        TimeEntry.create!(organization: org, task: one, user: admin, started_at: 1.day.ago, ended_at: 1.day.ago + 4.hours, minutes: 240, source: "manual", phase: "qa")
        TimeEntry.create!(organization: org, task: two, user: dev, started_at: 1.day.ago, ended_at: 1.day.ago + 1.hour, minutes: 60, source: "manual")
      end
      get project_effort_path(project, sprint_id: sprint.id)
      doc = Nokogiri::HTML(response.body)
      tiles = doc.css(".stat-tile").to_h { |t| [ t.at_css(".stat-label").text.squish, t.at_css(".stat-value").text.squish ] }
      expect(tiles).to include("Tickets worked" => "2", "Estimated (dev + QA)" => "15h", "Development" => "11h", "QA" => "4h", "Total effort" => "15h")
      expect(response.body).to include("Sprint 9")

      get sprint_path(sprint)
      effort_rows = Nokogiri::HTML(response.body).css(".effort-table tbody tr").map { |tr| tr.css("th,td").map { |c| c.text.squish } }
      expect(effort_rows).to include(%w[Estimated 15h], %w[Development 11h], %w[QA 4h], [ "Actual (dev + QA)", "15h" ])
    end
  end

  describe "access" do
    it "keeps other organizations out and stops viewers from changing sprints" do
      sprint = make_sprint
      _other_org, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      get sprint_path(sprint)
      expect(response).to have_http_status(:not_found)
      patch start_sprint_path(sprint)
      expect(response).to have_http_status(:not_found)

      viewer = create(:user)
      in_tenant(org) do
        create(:membership, organization: org, user: viewer, role: Role.system("viewer"))
        project.project_memberships.create!(user: viewer, project_role: "viewer")
      end
      sign_out other_admin
      sign_in viewer
      get project_sprints_path(project)
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("New sprint")
      post project_sprints_path(project), params: { sprint: { name: "Nope", start_date: Date.current, end_date: Date.current + 1 } }
      expect(response).to have_http_status(:forbidden)
      patch start_sprint_path(sprint)
      expect(response).to have_http_status(:forbidden)
      expect(sprint.reload).to be_planned
    end
  end
end
