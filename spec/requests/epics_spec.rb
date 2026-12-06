require "rails_helper"

RSpec.describe "Epics", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }

  def make_epic(attrs = {}) = in_tenant(org) { Epic.create!({ organization: org, project: project, created_by: admin, name: "Checkout" }.merge(attrs)) }
  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  before { sign_in admin }

  describe "organization naming" do
    it "defaults to Epic / Epics and shows the organization's own word everywhere" do
      get project_epics_path(project)
      expect(response.body).to include("Epics", "No epics yet")

      patch organizations_settings_path, params: { organization: { epic_label: "Module" } }
      expect(org.reload.epic_label).to eq("Module")
      expect(org.epic_label_plural).to eq("Modules")

      get project_epics_path(project)
      expect(response.body).to include("No modules yet", "New module")
      get project_path(project)
      expect(response.body).to match(/Modules\s*<span class="tab-count">/)
    end

    it "accepts a custom plural and rejects odd or long labels" do
      patch organizations_settings_path, params: { organization: { epic_label: "Story", epic_label_plural: "Stories" } }
      expect(org.reload.epic_label_plural).to eq("Stories")
      patch organizations_settings_path, params: { organization: { epic_label: "<b>x</b>" } }
      expect(response).to have_http_status(:unprocessable_content)
      patch organizations_settings_path, params: { organization: { epic_label: "a" * 31 } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(org.reload.epic_label).to eq("Story")
    end

    it "falls back to Epic when the label is cleared" do
      patch organizations_settings_path, params: { organization: { epic_label: "Module" } }
      patch organizations_settings_path, params: { organization: { epic_label: "" } }
      expect(org.reload.epic_label).to eq("Epic")
    end
  end

  describe "CRUD" do
    it "creates, shows, edits and deletes an epic, keeping its tasks" do
      post project_epics_path(project), params: { epic: { name: "Payments", description: "All things money", color: "emerald", due_date: Date.tomorrow } }
      epic = Tenant.unscoped { Epic.find_by!(name: "Payments") }
      expect(response).to redirect_to(epic_path(epic))
      expect(epic.created_by).to eq(admin)

      task = make_task(epic: epic)
      get epic_path(epic)
      expect(response.body).to include("Payments", task.key)

      patch epic_path(epic), params: { epic: { name: "Billing", status: "done" } }
      expect(epic.reload).to have_attributes(name: "Billing", status: "done")

      delete epic_path(epic)
      expect(Tenant.unscoped { Epic.exists?(epic.id) }).to be(false)
      expect(task.reload.epic_id).to be_nil
    end

    it "rejects a blank or duplicate name" do
      make_epic(name: "Checkout")
      post project_epics_path(project), params: { epic: { name: "checkout" } }
      expect(response).to have_http_status(:unprocessable_content)
      post project_epics_path(project), params: { epic: { name: "" } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "shows progress from the tasks inside" do
      epic = make_epic
      in_tenant(org) { TaskStatus.ensure_defaults! }
      done = in_tenant(org) { TaskStatus.find_by!(category: "done") }
      make_task(epic: epic, task_status: done)
      make_task(epic: epic)
      expect(in_tenant(org) { epic.progress }).to include(total: 2, done: 1, percent: 50)
      get project_epics_path(project)
      expect(response.body).to include("1 / 2 tasks done")
    end
  end

  describe "linking tasks" do
    it "lets a task pick an epic of its own project, filters by it, and refuses other projects' epics" do
      epic = make_epic
      other_project = in_tenant(org) { create(:project, organization: org, project_manager: admin) }
      foreign = in_tenant(org) { Epic.create!(organization: org, project: other_project, created_by: admin, name: "Elsewhere") }
      in_tenant(org) { TaskStatus.ensure_defaults! }

      post project_tasks_path(project), params: { task: { title: "Pay button", epic_id: epic.id } }
      task = Tenant.unscoped { Task.find_by(title: "Pay button") }
      expect(task).to be_present, response.body[/alert[^<]*<[^>]*>[^<]*/m].to_s
      expect(task.epic_id).to eq(epic.id)

      plain = make_task(title: "Unrelated")
      get project_tasks_path(project, epic: epic.id)
      expect(response.body).to include("Pay button")
      expect(response.body).not_to include("Unrelated")
      get project_tasks_path(project, epic: "none")
      expect(response.body).to include(plain.title)
      expect(response.body).not_to include("Pay button")

      patch task_path(task), params: { task: { epic_id: foreign.id } }
      expect(task.reload.epic_id).to eq(epic.id)
    end

    it "offers the epic field on the task form and page" do
      make_epic(name: "Checkout")
      get new_project_task_path(project)
      expect(response.body).to include("task_epic_id", "Checkout")
      task = make_task
      get task_path(task)
      expect(response.body).to include("task_epic_id")
    end
  end

  describe "access" do
    it "hides epics of other organizations and read-only roles can't change them" do
      epic = make_epic
      other_org, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      get epic_path(epic)
      expect(response).to have_http_status(:not_found)
      patch epic_path(epic), params: { epic: { name: "Hacked" } }
      expect(response).to have_http_status(:not_found)
      expect(other_org).to be_present
      expect(epic.reload.name).to eq("Checkout")

      viewer = create(:user)
      in_tenant(org) do
        create(:membership, organization: org, user: viewer, role: Role.system("viewer"))
        project.project_memberships.create!(user: viewer, project_role: "viewer")
      end
      sign_out other_admin
      sign_in viewer
      get project_epics_path(project)
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("New epic")
      post project_epics_path(project), params: { epic: { name: "Nope" } }
      expect(response).to have_http_status(:forbidden)
      expect(Tenant.unscoped { Epic.where(name: "Nope").count }).to eq(0)
    end
  end

  describe "on the board and the Gantt chart" do
    let!(:epic) { make_epic(name: "Checkout", color: "rose") }
    let!(:inside) { make_task(title: "Pay button", epic: epic, start_date: Date.current, due_date: Date.current + 3) }
    let!(:outside) { make_task(title: "Unrelated", start_date: Date.current, due_date: Date.current + 2) }

    it "shows the epic on board cards and filters the board by it" do
      get project_board_path(project)
      expect(response.body).to include("card-epic", "Checkout")
      get project_board_path(project, epic: epic.id)
      expect(response.body).to include("Pay button")
      expect(response.body).not_to include("Unrelated")
      get project_board_path(project, epic: "none")
      expect(response.body).to include("Unrelated")
      expect(response.body).not_to include("Pay button")
    end

    it "labels, filters, groups and colours Gantt bars by epic" do
      get project_gantt_path(project)
      expect(response.body).to include("gantt-epic")
      expect(response.body).not_to include("epic-rose")
      get project_gantt_path(project, by: "epic")
      expect(response.body).to include("epic-rose")
      expect(response.body.index("Pay button")).to be < response.body.index("Unrelated")
      get project_gantt_path(project, epic: epic.id, scale: "month")
      expect(response.body).to include("Pay button")
      expect(response.body).not_to include("Unrelated")
    end

    it "uses the organization's own word in the filters" do
      patch organizations_settings_path, params: { organization: { epic_label: "Module" } }
      get project_board_path(project)
      expect(response.body).to include("Any module")
      get project_gantt_path(project)
      expect(response.body).to include("Group &amp; colour by module")
    end
  end

  describe "stories between an epic and its tasks" do
    let!(:epic) { make_epic(name: "Checkout") }
    let!(:story) { make_task(title: "Pay with card", task_type: "story", epic: epic) }

    it "gives tasks under a story the story's epic, and moves them along with it" do
      child = make_task(title: "Card form", parent: story, epic: nil)
      expect(child.epic_id).to eq(epic.id)

      other = make_epic(name: "Search")
      in_tenant(org) { story.update!(epic: other) }
      expect(child.reload.epic_id).to eq(other.id)
    end

    it "only allows a story at the top level" do
      parent = make_task
      sub = in_tenant(org) { build(:task, organization: org, project: project, parent: parent, task_type: "story") }
      expect(in_tenant(org) { sub.valid? }).to be(false)
      expect(sub.errors[:task_type].join).to match(/top-level/)
    end

    it "counts the work inside a story, not the story itself, in the epic's progress" do
      in_tenant(org) { TaskStatus.ensure_defaults! }
      done = in_tenant(org) { TaskStatus.find_by!(category: "done") }
      make_task(parent: story, task_status: done)
      make_task(parent: story)
      lone_story = make_task(title: "Empty story", task_type: "story", epic: epic)
      expect(lone_story).to be_present
      # 2 child tasks + the childless story = 3 work items, 1 done
      expect(in_tenant(org) { epic.progress }).to include(total: 3, done: 1, percent: 33)
    end

    it "lists stories on the epic page with their progress, and offers adding one" do
      make_task(title: "Card form", parent: story)
      make_task(title: "Direct task", epic: epic)
      get epic_path(epic)
      expect(response.body).to include("Stories", "Pay with card", "Add story", "Tasks without a story", "Direct task")
      doc = Nokogiri::HTML(response.body)
      direct_titles = doc.css(".card").last.text
      expect(direct_titles).not_to include("Card form")
    end

    it "pre-fills a new story from the epic page and shows story wording on the story page" do
      get new_project_task_path(project, epic_id: epic.id, type: "story")
      expect(response.body).to match(/<option selected="selected" value="story">Story/)
      get task_path(story)
      expect(response.body).to include("Tasks in this story", "Add task")
    end

    it "uses the organization's own word for stories" do
      patch organizations_settings_path, params: { organization: { story_label: "Feature", story_label_plural: "Features" } }
      expect(org.reload.story_label_plural).to eq("Features")
      get epic_path(epic)
      expect(response.body).to include("Features", "Add feature")
      get task_path(story)
      expect(response.body).to include("Tasks in this feature")
      get project_tasks_path(project)
      expect(response.body).to include(">Feature</option>")
    end
  end

  describe "analytics" do
    it "charts the epic's tasks on its page, and shows no charts while it is empty" do
      epic = make_epic
      get epic_path(epic)
      expect(response.body).not_to include("data-controller=\"chart\"")

      make_task(epic: epic, priority: "high")
      make_task(epic: epic, priority: "low")
      get epic_path(epic)
      expect(response).to have_http_status(:ok)
      expect(response.body.scan("data-controller=\"chart\"").size).to eq(4)
      expect(response.body).to include("Status overview", "Priority breakdown", "Created vs completed", "Workload")
    end
  end

  describe "new epic page" do
    it "explains what an epic is, why to create one and how, using the organization's own word" do
      get new_project_epic_path(project)
      expect(response.body).to include("What is an epic?", "Why create one?", "How to create and use it")
      html = Nokogiri::HTML(response.body)
      expect(html.css(".form-step").size).to eq(3)
      expect(html.css(".swatches input[type=radio]").size).to eq(Epic::COLORS.size)
      expect(html.css(".epic-preview [data-epic-form-target=title]")).not_to be_empty

      patch organizations_settings_path, params: { organization: { epic_label: "Module" } }
      get new_project_epic_path(project)
      expect(response.body).to include("What is a module?", "About modules")
    end
  end
end
