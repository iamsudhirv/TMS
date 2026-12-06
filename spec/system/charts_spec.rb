require "rails_helper"

RSpec.describe "Highcharts in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }

  before do
    project = in_tenant(org) { create(:project, organization: org, project_manager: user, name: "Apollo", code: "APO", status: "active") }
    in_tenant(org) do
      TaskStatus.ensure_defaults!
      done = TaskStatus.find_by!(name: "Done")
      late = Array.new(3) { |i| create(:task, organization: org, project: project, due_date: Date.current - (i + 1) * 5) }
      2.times { create(:task, organization: org, project: project, task_status: done) }
      late.first.assignees << user
      TimeEntry.create!(task: late.first, user: user, started_at: 2.hours.ago, ended_at: 1.hour.ago, minutes: 60)
    end
    sign_in user
  end

  it "renders every dashboard chart with no CSP violations or script errors" do
    visit dashboard_path
    expect(page).to have_css(".highcharts-container", minimum: 6, wait: 15)
    expect(page).to have_css(".highcharts-pie-series .highcharts-point", minimum: 2)
    expect(page).to have_css(".highcharts-line-series, .highcharts-column-series, .highcharts-bar-series", minimum: 5)
    expect(page).to have_css(".highcharts-bar-series .highcharts-point") # horizontal workload chart
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "renders the reports charts and shows tooltips on hover" do
    visit report_path
    expect(page).to have_css(".highcharts-container", minimum: 4, wait: 15)
    find(".highcharts-column-series .highcharts-point", match: :first).hover
    expect(page).to have_css(".highcharts-tooltip", wait: 5)
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end
end
