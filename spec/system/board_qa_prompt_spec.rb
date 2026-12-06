require "rails_helper"

RSpec.describe "Ready for QA prompt and list columns on the board", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: user, name: "Apollo", code: "APO", status: "active") } }
  let!(:task) { in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.ready_for_qa!; create(:task, organization: org, project: project, title: "Ship checkout") } }

  # CSRF checks are on in development and production, so the popup's form must carry a valid token.
  around do |example|
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  before { sign_in user }

  it "asks who should test the ticket after it is moved to Ready for QA, then assigns them" do
    visit project_board_path(project)
    card = find(".board-card", text: "Ship checkout", wait: 10)
    card.hover # the "Move to" select only shows on hover
    card.find("select").select("Ready for QA")
    expect(page).to have_css("#qa-modal.show", wait: 10)
    expect(page).to have_css("#qa-modal-title", text: "APO-")
    select user.full_name, from: "QA member"
    click_button "Assign QA"
    expect(page).to have_content("is ready for QA", wait: 10)
    expect(page).to have_css(".chip", text: "QA · #{user.first_name}")
    expect(page).to have_no_content("No QA assigned")
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "keeps a 'No QA assigned' chip on the card when the popup is skipped, and reopens it from there" do
    in_tenant(org) { task.update!(task_status: TaskStatus.ready_for_qa!) }
    visit project_board_path(project)
    click_button "No QA assigned · Assign QA", wait: 10
    expect(page).to have_css("#qa-modal.show #qa_assignee_id:focus", wait: 5) # focused once the open animation has finished
    find("#qa-modal .btn-outline-secondary", text: "Later").click
    expect(page).to have_no_css("#qa-modal.show", wait: 5)
    expect(page).to have_button("No QA assigned · Assign QA")
  end

  it "lists tickets with the columns picked in the Columns menu" do
    visit project_board_path(project, view: "list")
    expect(page).to have_css("th", text: /priority/i, wait: 10)
    click_button "Columns (4)"
    check "Reporter"
    expect(page).to have_css("th", text: /reporter/i, wait: 10)
    expect(page).to have_css("th", text: /priority/i)
  end
end
