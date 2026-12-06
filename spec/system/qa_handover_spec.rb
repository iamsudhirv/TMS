require "rails_helper"

RSpec.describe "Hand a ticket to QA in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:admin) { org_and_user.last }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let!(:qa) do
    create(:user, first_name: "Quinn", last_name: "Tester").tap do |user|
      in_tenant(org) do
        create(:membership, organization: org, user: user, role: Role.system("qa"))
        project.project_memberships.create!(user: user, project_role: "member")
      end
    end
  end
  let!(:ticket) { in_tenant(org) { TaskStatus.ensure_defaults!; create(:task, organization: org, project: project, title: "Checkout bug", hours_required: 8) } }

  it "assigns to QA, shows the new status, and QA then approves" do
    sign_in admin
    visit task_path(ticket)
    within("#effort") do
      select "Quinn Tester", from: "qa_assignee_id"
      fill_in "qa_hours_required", with: "3"
      click_button "Assign to QA"
    end
    expect(page).to have_text("ready for QA", wait: 10)
    expect(page).to have_css(".status-select option[selected]", text: "Ready for QA", visible: :all)
    within("#effort") { expect(page).to have_css(".owner-box.stage-qa", text: "Quinn Tester") }

    sign_out admin
    sign_in qa
    visit task_path(ticket)
    within("#effort") { click_button "Approve & hand to reporter" }
    expect(page).to have_text("handed to", wait: 10)
    within("#effort") { expect(page).to have_css(".owner-box.stage-verify").and have_css(".lifecycle-step.current", text: "Verify") }
    errors = browser_errors.reject { |m| m.include?("favicon") || m.include?("fonts.g") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end
end
