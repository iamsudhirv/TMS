require "rails_helper"

RSpec.describe "Editing in place on My tasks", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: user, name: "Apollo", code: "APO", status: "active") } }
  let!(:task) { in_tenant(org) { TaskStatus.ensure_defaults!; create(:task, organization: org, project: project, title: "Ship checkout", assignees: [ user ], hours_required: 4) } }

  before { sign_in user }

  it "edits hours and a date on click and keeps them after a reload" do
    visit my_tasks_path
    find("[data-cell-edit-field-value=hours_required] .cell-edit-display", wait: 10).click
    input = find("[data-cell-edit-field-value=hours_required] input", wait: 5)
    input.fill_in with: "7.5"
    input.send_keys(:enter)
    expect(page).to have_css("[data-cell-edit-field-value=hours_required] .cell-edit-display", text: "7.5h", wait: 10)

    find("[data-cell-edit-field-value=due_date] .cell-edit-display").click
    date_input = find("[data-cell-edit-field-value=due_date] input", wait: 5)
    # typing into a native date control is browser-specific, so set the value the way a date picker would
    page.execute_script("arguments[0].value = arguments[1]; arguments[0].dispatchEvent(new Event('change', { bubbles: true }))", date_input, Date.current.next_month.iso8601)
    expect(page).to have_css("[data-cell-edit-field-value=due_date] .cell-edit-display", text: Date.current.next_month.strftime("%b"), wait: 10)

    visit my_tasks_path
    expect(page).to have_css("[data-cell-edit-field-value=hours_required] .cell-edit-display", text: "7.5h", wait: 10)
    expect(in_tenant(org) { task.reload.hours_required.to_f }).to eq(7.5)
    errors = browser_errors.reject { |m| m.include?("favicon") || m.include?("fonts.g") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "shows the reason when a value is refused and puts the old one back" do
    visit my_tasks_path
    find("[data-cell-edit-field-value=hours_required] .cell-edit-display", wait: 10).click
    input = find("[data-cell-edit-field-value=hours_required] input", wait: 5)
    input.fill_in with: "-2"
    input.send_keys(:enter)
    expect(page).to have_css(".cell-edit-toast", wait: 10)
    expect(page).to have_css("[data-cell-edit-field-value=hours_required] .cell-edit-display", text: "4h")
  end
end
