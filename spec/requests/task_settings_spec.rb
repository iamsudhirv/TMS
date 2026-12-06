require "rails_helper"

RSpec.describe "Task settings page", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }

  before do
    in_tenant(org) { TaskStatus.ensure_defaults! }
    sign_in admin
  end

  def order = in_tenant(org) { TaskStatus.ordered.pluck(:name) }

  it "shows tabs with counts, usage per item, the default status and colour swatches" do
    in_tenant(org) do
      create(:task, organization: org, project: project)
      create(:task, organization: org, project: project)
      TaskCategory.create!(name: "Development", color: "indigo")
      Label.create!(name: "urgent", color: "rose")
    end
    get task_options_path
    doc = Nokogiri::HTML(response.body)
    expect(doc.css(".settings-tabs .nav-link").map { |t| t.text.squish }).to eq([ "Statuses 5", "Categories 1", "Labels 1" ])
    todo_row = doc.css("[data-sortable-target=item]").first
    expect(todo_row.text).to include("To Do", "2 tasks", "Default for new tasks")
    expect(doc.css(".swatch").size).to be >= TaskStatus::COLORS.size * 4
    expect(response.body).to include("How statuses work", "Add a status", "Drag to reorder")
  end

  it "opens on the tab you came from after saving" do
    post task_option_kind_path("labels"), params: { task_option: { name: "frontend", color: "sky" } }
    expect(response).to redirect_to(task_options_path(tab: "labels"))
    follow_redirect!
    expect(Nokogiri::HTML(response.body).at_css("#pane-labels")["class"]).to include("active")
    get task_options_path(tab: "nonsense")
    expect(Nokogiri::HTML(response.body).at_css("#pane-statuses")["class"]).to include("active")
  end

  describe "reordering statuses" do
    it "saves a new order and refuses incomplete or foreign id lists" do
      ids = in_tenant(org) { TaskStatus.ordered.pluck(:id) }
      patch reorder_task_statuses_path, params: { ids: ids.reverse }, as: :json
      expect(response).to have_http_status(:no_content)
      expect(order).to eq([ "Done", "Blocked", "In Review", "In Progress", "To Do" ])

      patch reorder_task_statuses_path, params: { ids: ids.first(3) }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      other = create(:organization)
      foreign = in_tenant(other) { TaskStatus.ensure_defaults!; TaskStatus.pluck(:id) }
      patch reorder_task_statuses_path, params: { ids: foreign }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(order).to eq([ "Done", "Blocked", "In Review", "In Progress", "To Do" ])
    end

    it "uses the new first status for new tasks" do
      ids = in_tenant(org) { TaskStatus.ordered.pluck(:id) }
      patch reorder_task_statuses_path, params: { ids: ids.rotate(1) }, as: :json
      task = in_tenant(org) { create(:task, organization: org, project: project) }
      expect(in_tenant(org) { task.reload.task_status.name }).to eq("In Progress")
    end

    it "is only for people who can configure" do
      dev = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: dev, role: Role.system("team_member")) }
      sign_out admin
      sign_in dev
      patch reorder_task_statuses_path, params: { ids: in_tenant(org) { TaskStatus.pluck(:id) } }, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end

  it "stops deleting a status that tasks use or the last status, and explains why" do
    in_tenant(org) { create(:task, organization: org, project: project) }
    get task_options_path
    doc = Nokogiri::HTML(response.body)
    row = doc.css("[data-sortable-target=item]").find { |r| r.at_css(".chip").text == "To Do" }
    expect(row.at_css(".option-actions span[title]")["title"]).to include("1 task use this status")
    expect(row.css("button[disabled]").map(&:text)).to include("Delete")
    done_row = doc.css("[data-sortable-target=item]").find { |r| r.at_css(".chip").text == "Done" }
    expect(done_row.css("form[action$='/statuses/#{in_tenant(org) { TaskStatus.find_by!(name: 'Done').id }}'] input[value=delete]")).to be_present
  end

  it "warns before deleting a label that is in use" do
    task = in_tenant(org) { create(:task, organization: org, project: project) }
    label = in_tenant(org) { Label.create!(name: "urgent", color: "rose") }
    in_tenant(org) { task.labels << label }
    get task_options_path(tab: "labels")
    expect(response.body).to include("It is used on 1 task and will be removed from them")
    delete destroy_task_option_path("labels", label)
    expect(in_tenant(org) { [ Label.exists?(label.id), TaskLabel.count ] }).to eq([ false, 0 ])
  end

  it "is read-only for people who cannot configure" do
    dev = create(:user)
    in_tenant(org) { create(:membership, organization: org, user: dev, role: Role.system("team_member")) }
    sign_out admin
    sign_in dev
    get task_options_path
    expect(response.body).to include("You can view these settings")
    expect(response.body).not_to include("Add a status", "drag-handle", "inline-edit#edit")
  end

  it "validates names and colours on the server" do
    post task_option_kind_path("labels"), params: { task_option: { name: "x" * 60, color: "sky" } }
    expect(flash[:alert]).to be_present
    post task_option_kind_path("categories"), params: { task_option: { name: "Ok", color: "javascript:alert(1)" } }
    expect(flash[:alert]).to be_present
    expect(in_tenant(org) { [ Label.count, TaskCategory.count ] }).to eq([ 0, 0 ])
  end
end
