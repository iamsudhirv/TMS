require "rails_helper"

RSpec.describe "Charts on the effort page", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: user, name: "Apollo", code: "APO", status: "active") } }

  before do
    in_tenant(org) do
      TaskStatus.ensure_defaults!
      4.times do
        task = create(:task, organization: org, project: project, assignees: [ user ], task_status: TaskStatus.completed, due_date: 3.days.ago.to_date)
        task.update_columns(completed_at: 4.days.ago)
        TimeEntry.create!(organization: org, task: task, user: user, started_at: 2.days.ago, ended_at: 2.days.ago + 90.minutes, minutes: 90, source: "manual", phase: "dev")
      end
    end
    sign_in user
  end

  it "draws every chart without console errors" do
    visit effort_report_path
    expect(page).to have_css("#effort-charts .highcharts-container", count: 2, wait: 15)
    expect(page).to have_css("#performance-charts .highcharts-container", minimum: 3)
    errors = browser_errors.reject { |m| m.include?("favicon") || m.include?("fonts.g") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end
end
