require "rails_helper"

RSpec.describe "Add popups on the task page", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: user, name: "Apollo", code: "APO", status: "active") } }
  let!(:task) { in_tenant(org) { TaskStatus.ensure_defaults!; create(:task, organization: org, project: project, title: "Ship checkout") } }

  before { sign_in user }

  it "adds a subtask and a pull request from + popups, with a hover hint on each button" do
    visit task_path(task)
    expect(page).to have_css("#subtasks button.add-btn[title='Add subtask']", wait: 10)
    expect(page).to have_css("#pull-requests button.add-btn[title='Add pull request']")
    expect(page).to have_no_field("subtask_title") # the form lives in the popup until it is opened

    find("#subtasks button.add-btn").click
    expect(page).to have_css("#subtask-modal.show #subtask_title:focus", wait: 5)
    fill_in "subtask_title", with: "Write tests"
    click_button "Create"
    expect(page).to have_css("#subtasks .task-title-link", text: "Write tests", wait: 10)

    find("#pull-requests button.add-btn").click
    expect(page).to have_css("#pr-add-modal.show", wait: 5)
    find("#pr-add-modal input[type=url]").set("https://github.com/acme/web/pull/7")
    click_button "Add PR"
    expect(page).to have_css("#pull-requests a", text: "acme/web#7", wait: 10)
    errors = browser_errors.reject { |m| m.include?("favicon") || m.include?("fonts.g") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "shows the project's tickets in the link popup, narrows them as you type and fills the key when one is picked" do
    in_tenant(org) { create(:task, organization: org, project: project, title: "Payment gateway") }
    in_tenant(org) { create(:task, organization: org, project: project, title: "Login page") }
    visit task_path(task)
    find("#dependencies button.add-btn", wait: 10).click
    input = find("#link-modal input[name='task_dependency[depends_on_key]']", wait: 5)
    expect(page).to have_css("#link-modal .ticket-picker-item", text: "Payment gateway", wait: 5)
    expect(page).to have_css("#link-modal .ticket-picker-item", text: "Login page")
    input.send_keys("pay")
    expect(page).to have_no_css("#link-modal .ticket-picker-item", text: "Login page", wait: 5)
    find("#link-modal .ticket-picker-item", text: "Payment gateway").click
    expect(input.value).to match(/\AAPO-\d+\z/)
    click_button "Link"
    expect(page).to have_css("#dependencies .work-items", text: "Payment gateway", wait: 10)
  end
end
