require "rails_helper"

RSpec.describe "Adding a PR link from the board", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: user, name: "Apollo", code: "APO", status: "active") } }

  before do
    in_tenant(org) do
      TaskStatus.ensure_defaults!
      status = TaskStatus.create!(name: "PR Created", category: "in_progress", color: "violet", position: 9)
      create(:task, organization: org, project: project, title: "Ship checkout", task_status: status)
    end
    sign_in user
  end

  # CSRF checks are off in tests by default; they are on in development and production, where the popup once failed.
  around do |example|
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  it "opens a popup from the card, saves the URL and then shows the link" do
    visit project_board_path(project)
    find("button.pr-add[title=\"Add PR link\"]", wait: 10).click
    expect(page).to have_css("#pr-modal.show", wait: 5)
    expect(page).to have_css("#pr-modal-title", text: "APO-")
    fill_in "Pull request URL", with: "https://github.com/acme/web/pull/99"
    click_button "Save"
    expect(page).to have_css("a.pr-link", text: "acme/web#99", wait: 10)
    expect(page).to have_no_css("button.pr-add")
    expect(find("a.pr-link")[:href]).to eq("https://github.com/acme/web/pull/99")
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end
end
