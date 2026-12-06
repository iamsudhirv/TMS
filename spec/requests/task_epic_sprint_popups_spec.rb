require "rails_helper"

RSpec.describe "Add epic / sprint popups on the task page", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let!(:task) { in_tenant(org) { create(:task, organization: org, project: project) } }
  let(:stream) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before { sign_in admin }

  it "shows both popups and their trigger links on the task page" do
    get task_path(task)
    expect(response.body).to include('id="epic-modal"', 'id="sprint-modal"', 'data-bs-target="#epic-modal"', 'data-bs-target="#sprint-modal"')
  end

  it "creates an epic, puts the task in it and lands back on the task page" do
    post task_epics_path(task), params: { epic: { name: "Checkout", color: Epic::COLORS.first } }
    expect(response).to redirect_to(task_path(task))
    in_tenant(org) { expect(task.reload.epic&.name).to eq("Checkout") }
  end

  it "streams epic errors back into the popup instead of leaving the page" do
    in_tenant(org) { Epic.create!(organization: org, project: project, created_by: admin, name: "Checkout", color: Epic::COLORS.first) }
    post task_epics_path(task), params: { epic: { name: "checkout", color: Epic::COLORS.first } }, headers: stream
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('target="epic-modal-errors"', "Name has already been taken")
  end

  it "creates a sprint, moves the task into it and lands back on the task page" do
    post task_sprints_path(task), params: { sprint: { name: "Sprint 9", start_date: Date.current, end_date: Date.current + 13 } }
    expect(response).to redirect_to(task_path(task))
    in_tenant(org) { expect(task.reload.sprint&.name).to eq("Sprint 9") }
  end

  it "streams sprint errors back into the popup" do
    post task_sprints_path(task), params: { sprint: { name: "Bad", start_date: Date.current + 5, end_date: Date.current } }, headers: stream
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('target="sprint-modal-errors"')
    in_tenant(org) { expect(task.reload.sprint_id).to be_nil }
  end
end

RSpec.describe "Add category / label popups on the task page", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let!(:task) { in_tenant(org) { create(:task, organization: org, project: project) } }
  let(:stream) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before { sign_in admin }

  it "shows both popups and their trigger links" do
    get task_path(task)
    expect(response.body).to include('id="category-modal"', 'id="label-modal"', 'data-bs-target="#category-modal"', 'data-bs-target="#label-modal"')
  end

  it "creates a category and sets it on the task" do
    post task_categories_path(task), params: { category: { name: "Backend", color: TaskCategory::COLORS.first } }
    expect(response).to redirect_to(task_path(task))
    in_tenant(org) { expect(task.reload.task_category&.name).to eq("Backend") }
  end

  it "creates a label and adds it next to the existing ones" do
    in_tenant(org) { task.labels << Label.create!(organization: org, name: "Old", color: Label::COLORS.first) }
    post task_labels_path(task), params: { label: { name: "Urgent", color: Label::COLORS.last } }
    expect(response).to redirect_to(task_path(task))
    in_tenant(org) { expect(task.reload.labels.map(&:name)).to contain_exactly("Old", "Urgent") }
  end

  it "streams errors back into the popups" do
    in_tenant(org) { TaskCategory.create!(organization: org, name: "Backend", color: TaskCategory::COLORS.first); Label.create!(organization: org, name: "Urgent", color: Label::COLORS.first) }
    post task_categories_path(task), params: { category: { name: "backend", color: TaskCategory::COLORS.first } }, headers: stream
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('target="category-modal-errors"', "Name has already been taken")
    post task_labels_path(task), params: { label: { name: "urgent", color: Label::COLORS.first } }, headers: stream
    expect(response.body).to include('target="label-modal-errors"', "Name has already been taken")
  end

  it "does not let people without task-settings permission create them" do
    viewer = create(:user)
    in_tenant(org) { create(:membership, organization: org, user: viewer, role: Role.system("team_member")); project.project_memberships.create!(user: viewer) }
    sign_out admin
    sign_in viewer
    post task_labels_path(task), params: { label: { name: "Sneaky", color: Label::COLORS.first } }
    expect(in_tenant(org) { Label.exists?(name: "Sneaky") }).to be(false)
  end
end
