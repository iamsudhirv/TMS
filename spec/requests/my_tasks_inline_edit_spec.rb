require "rails_helper"

RSpec.describe "My tasks: click to edit", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "ABC") } }
  let!(:task) { in_tenant(org) { create(:task, organization: org, project: project, title: "Ship login", assignees: [ admin ], hours_required: 4, due_date: Date.current + 5) } }

  before { sign_in admin }

  it "offers click-to-edit hours, start, due and priority on rows the person may edit" do
    get my_tasks_path
    cells = Nokogiri::HTML(response.body).css("table [data-controller=cell-edit]")
    expect(cells.map { |c| c["data-cell-edit-field-value"] }).to contain_exactly("priority", "hours_required", "start_date", "due_date")
    expect(cells.find { |c| c["data-cell-edit-field-value"] == "hours_required" }["data-cell-edit-value-value"]).to eq("4.0")
  end

  it "does not offer editing to people who cannot update the task" do
    viewer = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: viewer, role: Role.system("viewer"))
      project.project_memberships.create!(user: viewer)
      task.assignees << viewer
    end
    sign_out admin
    sign_in viewer
    get my_tasks_path
    expect(response.body).to include("Ship login")
    expect(Nokogiri::HTML(response.body).css("table [data-controller=cell-edit]")).to be_empty
  end

  it "saves a field over JSON and returns the cell's new markup" do
    patch task_path(task), params: { field: "hours_required", task: { hours_required: "6.5" } }, as: :json
    body = response.parsed_body
    expect(body).to include("ok" => true, "field" => "hours_required", "html" => "6.5h", "value" => "6.5")
    expect(in_tenant(org) { task.reload.hours_required.to_f }).to eq(6.5)

    patch task_path(task), params: { field: "priority", task: { priority: "critical" } }, as: :json
    expect(response.parsed_body["html"]).to include("Critical")
    expect(in_tenant(org) { task.reload.priority }).to eq("critical")
  end

  it "reports a due date in the past as overdue, and clears a value that was emptied" do
    patch task_path(task), params: { field: "due_date", task: { due_date: (Date.current - 2).to_s } }, as: :json
    expect(response.parsed_body).to include("ok" => true, "overdue" => true)
    patch task_path(task), params: { field: "hours_required", task: { hours_required: "" } }, as: :json
    expect(response.parsed_body).to include("ok" => true, "html" => "—")
    expect(in_tenant(org) { task.reload.hours_required }).to be_nil
  end

  it "refuses invalid values with the reason, and leaves the ticket alone" do
    patch task_path(task), params: { field: "hours_required", task: { hours_required: "-3" } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body).to include("ok" => false)
    expect(response.parsed_body["error"]).to be_present
    expect(in_tenant(org) { task.reload.hours_required.to_f }).to eq(4.0)
  end

  it "rejects edits from people who cannot update the task" do
    viewer = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: viewer, role: Role.system("viewer"))
      project.project_memberships.create!(user: viewer)
    end
    sign_out admin
    sign_in viewer
    patch task_path(task), params: { field: "hours_required", task: { hours_required: "1" } }, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(in_tenant(org) { task.reload.hours_required.to_f }).to eq(4.0)
  end
end
