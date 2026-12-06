require "rails_helper"

RSpec.describe "Task page (Jira-style)", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "ABC") } }
  let!(:task) { in_tenant(org) { create(:task, organization: org, project: project, title: "Ship login", description: "Details here") } }

  def user_with(role)
    u = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u)
    end
    u
  end

  before { sign_in admin }

  it "shows the key, inline-editable title/description, status select, details, tabs and sections" do
    get task_path(task)
    body = response.body
    expect(body).to include("ABC-1", "Ship login", "Details here", "Copy link", "type-tile", "status-select", "Assignees", "Reporter", "Labels", "Priority",
                            "Time tracking", "Watchers", "Linked work items", "Pull requests", "Attachments", "Subtasks", "Comments", "History", "Work log", 'data-controller="inline-edit"')
    expect(body).to include("Add subtask", "Add linked work item", "Add attachment", "Add pull request", "Link pull request", "Show more details", "Activity")
  end

  it "saves a single field in place from the sidebar" do
    patch task_path(task), params: { task: { priority: "critical" } }
    patch task_path(task), params: { task: { due_date: Date.tomorrow.to_s } }
    patch task_path(task), params: { task: { hours_required: "6" } }
    patch task_path(task), params: { task: { title: "Renamed", description: "New text" } }
    expect(in_tenant(org) { task.reload }).to have_attributes(priority: "critical", due_date: Date.tomorrow, hours_required: 6, title: "Renamed", description: "New text")
    get task_path(task)
    expect(response.body).to include("Renamed", "New text", "6h 00m required")
  end

  it "assigns and unassigns through the picker and 'Assign to me'" do
    dev = user_with("team_member")
    get task_path(task)
    expect(response.body).to include("Assign to me", "Unassigned", dev.full_name)
    patch task_path(task), params: { task: { assignee_ids: [ "", admin.id.to_s, dev.id.to_s ] } }
    expect(in_tenant(org) { task.assignees.map(&:id) }).to contain_exactly(admin.id, dev.id)
    get task_path(task)
    expect(response.body).not_to include("Assign to me")
    patch task_path(task), params: { task: { assignee_ids: [ "" ] } }
    expect(in_tenant(org) { task.assignees.count }).to eq(0)
  end

  it "adds and clears labels through the picker" do
    label = in_tenant(org) { create(:label, organization: org, name: "backend") }
    patch task_path(task), params: { task: { label_ids: [ "", label.id.to_s ] } }
    get task_path(task)
    expect(response.body).to include("backend")
    patch task_path(task), params: { task: { label_ids: [ "" ] } }
    expect(in_tenant(org) { task.labels.count }).to eq(0)
  end

  it "shows time tracking progress against the estimate" do
    in_tenant(org) { task.update!(hours_required: 2); task.time_entries.create!(user: admin, started_at: 1.hour.ago, ended_at: Time.current, minutes: 90) }
    get task_path(task)
    expect(response.body).to include("1h 30m logged", "2h 00m required", "0h 30m remaining")
  end

  it "renders a read-only page for viewers (no edit controls)" do
    viewer = user_with("viewer")
    sign_out admin
    sign_in viewer
    get task_path(task)
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("inline-select", "Edit all fields", "edit-pencil", "Assign to me", "status-select")
    expect(response.body).to include("Ship login", "Details here")
  end

  it "keeps a blocked indicator and history entries" do
    other = in_tenant(org) { create(:task, organization: org, project: project) }
    in_tenant(org) { TaskDependency.create!(task: task, depends_on: other) }
    patch task_path(task), params: { task: { priority: "high" } }
    get task_path(task)
    expect(response.body).to include("Blocked", "is blocked by", "history-list")
  end

  it "turns web addresses into safe link chips and escapes everything else" do
    in_tenant(org) { task.update!(description: "See https://example.com/doc?a=1&b=2. <script>alert(1)</script> and javascript:alert(1)") }
    get task_path(task)
    expect(response.body).to include('class="link-chip"', 'href="https://example.com/doc?a=1&amp;b=2"', 'rel="noopener noreferrer nofollow"')
    expect(response.body).not_to include("<script>alert(1)</script>")
    expect(response.body).not_to include('href="javascript:')
  end

  it "offers @mention chips for the people involved and filters activity" do
    dev = user_with("team_member")
    in_tenant(org) { task.assignees << dev }
    get task_path(task)
    expect(response.body).to include("mention-chip", "data-username=\"#{dev.username}\"", 'data-controller="activity-filter"', 'data-kind="history"', 'data-kind="worklog"')
  end

  it "clamps long descriptions behind a show-more toggle" do
    in_tenant(org) { task.update!(description: "line\n" * 20) }
    get task_path(task)
    expect(response.body).to include("clamped", "Show full description")
  end

  it "loads Instrument Sans from Google Fonts and the CSP allows exactly those hosts" do
    get task_path(task)
    expect(response.body).to include("https://fonts.googleapis.com/css2?family=#{UiFont.find(UiFont::DEFAULT).google_family}", 'href="https://fonts.gstatic.com"')
    csp = response.headers["Content-Security-Policy"]
    expect(csp).to include("font-src 'self' data: https://fonts.gstatic.com", "style-src 'self' https://fonts.googleapis.com")
    expect(Rails.root.join("app/assets/builds/application.css").read).to include(UiFont.find(UiFont::DEFAULT).name)
    get dashboard_path
    sign_out admin
    get root_path
    expect(response.body).to include("fonts.googleapis.com")
  end

  it "renders the inline edit forms hidden so they never show next to the content" do
    get task_path(task)
    doc = Nokogiri::HTML(response.body)
    forms = doc.css('form[data-inline-edit-target="form"]')
    expect(forms.size).to eq(2) # title + description
    forms.each { |form| expect(form["hidden"]).not_to be_nil, "edit form must start hidden" }
    # and the read-only view is not hidden
    doc.css('[data-inline-edit-target="view"]').each { |el| expect(el["hidden"]).to be_nil }
  end

  it "makes the hidden attribute beat display utilities such as .d-flex" do
    css = Rails.root.join("app/assets/builds/application.css").read
    hidden_rule = css.rindex(/\[hidden\]\s*\{\s*display:\s*none\s*!important/)
    d_flex_rule = css.rindex(/\.d-flex\s*\{/)
    expect(hidden_rule).to be > d_flex_rule
  end

  it "offers a drag-and-drop upload area that still posts a normal multipart form" do
    get task_path(task)
    doc = Nokogiri::HTML(response.body)
    form = doc.at_css("form.upload-form")
    expect(form["enctype"]).to eq("multipart/form-data")
    expect(form.at_css("[data-controller=dropzone]")).to be_present
    expect(form.at_css(".dropzone")["data-action"]).to include("drop->dropzone#drop", "dragover->dropzone#dragover")
    input = form.at_css("input[type=file]")
    expect(input["multiple"]).not_to be_nil
    expect(input["accept"]).to include(".pdf", ".png", ".docx")
    expect(form.at_css("button[type=submit]")["disabled"]).not_to be_nil
    expect(response.body).to include("Drag &amp; drop files here", "25 MB each")
  end

  it "uses standard-size form controls in the task page forms" do
    get task_path(task)
    doc = Nokogiri::HTML(response.body)
    thin = doc.css(".task-page .form-control-sm, .task-page .form-select-sm")
    expect(thin).to be_empty
  end

  it "starts the subtask box empty instead of copying the task title" do
    get task_path(task)
    field = Nokogiri::HTML(response.body).at_css("#subtask_title")
    expect(field["value"].to_s).to eq("")
  end

  it "lists the project's tickets as link candidates, narrowed by key or title, without itself or what is already linked" do
    linked = in_tenant(org) { create(:task, organization: org, project: project, title: "Already blocker") }
    fresh = in_tenant(org) { create(:task, organization: org, project: project, title: "Payment gateway") }
    in_tenant(org) { TaskDependency.create!(task: task, depends_on: linked) }
    get candidates_task_dependencies_path(task)
    keys = response.parsed_body.map { |t| t["key"] }
    expect(keys).to include("ABC-#{fresh.number}")
    expect(keys).not_to include("ABC-#{task.number}", "ABC-#{linked.number}")
    get candidates_task_dependencies_path(task, q: "gateway")
    expect(response.parsed_body.map { |t| t["title"] }).to eq([ "Payment gateway" ])
    get candidates_task_dependencies_path(task, q: "ABC-#{fresh.number}")
    expect(response.parsed_body.map { |t| t["key"] }).to include("ABC-#{fresh.number}")
  end

  it "keeps link candidates away from people who cannot manage links" do
    viewer = user_with("viewer")
    sign_out admin
    sign_in viewer
    get candidates_task_dependencies_path(task)
    expect(response).to have_http_status(:forbidden)
  end
end
