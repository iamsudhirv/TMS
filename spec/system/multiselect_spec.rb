require "rails_helper"

RSpec.describe "Searchable multi-selects in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: user, code: "APO") } }
  let!(:people) do
    %w[Dina Dev Dara].map do |name|
      u = create(:user, first_name: name, last_name: "Person")
      in_tenant(org) { create(:membership, organization: org, user: u, role: Role.system("team_member")); project.project_memberships.create!(user: u) }
      u
    end
  end

  before do
    in_tenant(org) { %w[backend frontend urgent].each_with_index { |n, i| create(:label, organization: org, name: n, color: %w[sky rose amber][i]) } }
    sign_in user
  end

  it "picks several assignees and labels with search, keyboard and tags, then saves the task" do
    visit new_project_task_path(project)
    fill_in "task_title", with: "Multi select demo"
    expect(page).to have_css(".ms", count: 2, wait: 5)

    assignees = all(".ms").first
    assignees.find(".ms-search").click
    expect(assignees).to have_css(".ms-option", minimum: 3)
    assignees.find(".ms-search").send_keys("din")
    expect(assignees).to have_css(".ms-option", count: 1)
    assignees.find(".ms-option", text: "Dina Person").click
    assignees.find(".ms-search").set("")
    assignees.find(".ms-option", text: "Dev Person").click
    expect(assignees).to have_css(".ms-tag", count: 2)

    # keyboard: type, arrow, enter; then remove a tag with its ×
    assignees.find(".ms-search").send_keys("dar", :down, :enter)
    expect(assignees).to have_css(".ms-tag", count: 3)
    assignees.find(".ms-tag", text: "Dara Person").find(".ms-remove").click
    expect(assignees).to have_css(".ms-tag", count: 2)

    labels = all(".ms").last
    labels.find(".ms-search").click
    labels.find(".ms-option", text: "urgent").click
    labels.find(".ms-option", text: "backend").click
    expect(labels).to have_css(".ms-tag.chip-amber", text: "urgent")
    page.save_screenshot("/tmp/shots/new_task_multiselect.png") if ENV["SCREENSHOTS"]

    find("h1", match: :first).click # click away: the open menu would otherwise cover the submit button
    expect(labels).to have_css(".ms-menu", visible: :hidden)
    click_button "Create Task"
    expect(page).to have_text("APO-1 created", wait: 8)
    task = Tenant.unscoped { Task.find_by!(title: "Multi select demo") }
    expect(in_tenant(org) { task.assignees.map(&:first_name).sort }).to eq(%w[Dev Dina])
    expect(in_tenant(org) { task.labels.map(&:name).sort }).to eq(%w[backend urgent])
    expect(task.reporter_id).to eq(user.id)
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "closes on Escape and removes the last tag with Backspace" do
    visit new_project_task_path(project)
    labels = all(".ms").last
    labels.find(".ms-search").click
    labels.find(".ms-option", text: "frontend").click
    expect(labels).to have_css(".ms-tag", count: 1)
    labels.find(".ms-search").send_keys(:escape)
    expect(labels).to have_css(".ms-menu", visible: :hidden)
    labels.find(".ms-search").send_keys(:backspace)
    expect(labels).to have_no_css(".ms-tag")
  end
end
