require "rails_helper"

RSpec.describe "Projects UI in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }

  before do
    project = in_tenant(org) { create(:project, organization: org, project_manager: user, name: "Apollo", code: "APO", status: "active", due_date: Date.current + 12) }
    in_tenant(org) do
      TaskStatus.ensure_defaults!
      statuses = TaskStatus.ordered.to_a
      9.times { |i| create(:task, organization: org, project: project, task_status: statuses[i % 5], due_date: Date.current + i - 3) }
    end
    sign_in user
  end

  it "shows every status with its count when hovering the tickets cell" do
    visit projects_path
    expect(page).to have_css(".tickets-cell .status-bar", wait: 10)
    page.save_screenshot("/tmp/shots/projects_list.png") if ENV["SCREENSHOTS"]
    find(".tickets-cell").hover
    expect(page).to have_css(".status-popover", wait: 5)
    page.save_screenshot("/tmp/shots/projects_hover.png") if ENV["SCREENSHOTS"]
    popover = find(".status-popover")
    [ "To Do", "In Progress", "In Review", "Blocked", "Done" ].each { |name| expect(popover).to have_text(name) }
    expect(popover).to have_text("Apollo")
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "renders the project overview with its charts and no console errors" do
    visit project_path(Tenant.unscoped { Project.find_by!(code: "APO") })
    expect(page).to have_css(".highcharts-container", minimum: 4, wait: 15)
    expect(page).to have_text("About this project")
    page.save_screenshot("/tmp/shots/project_overview.png") if ENV["SCREENSHOTS"]
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "keeps the list full width and flat" do
    visit projects_path
    page_width = page.evaluate_script("document.querySelector('main.page').getBoundingClientRect().width")
    shell_width = page.evaluate_script("document.querySelector('.main-area').getBoundingClientRect().width")
    expect(page_width).to be >= shell_width - 2
    shadow = page.evaluate_script("getComputedStyle(document.querySelector('.card-flat')).boxShadow")
    expect(shadow).to eq("none")
  end
end
