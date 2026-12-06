require "rails_helper"

RSpec.describe "Projects list tickets and project overview", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Apollo", code: "APO", status: "active") } }

  before do
    in_tenant(org) { TaskStatus.ensure_defaults! }
    sign_in admin
  end

  def status(name) = in_tenant(org) { TaskStatus.find_by!(name: name) }
  def make(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  describe "projects list" do
    it "shows total, done and left tickets with a status bar for every project" do
      3.times { make }
      make(task_status: status("In Progress"))
      2.times { make(task_status: status("Done")) }
      empty = in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Empty", code: "EMP") }
      get projects_path
      doc = Nokogiri::HTML(response.body)
      cell = doc.css(".tickets-cell").find { |c| c["aria-label"].include?("Apollo") }
      expect(cell["aria-label"]).to eq("Apollo: 6 tickets, 2 done, 4 left")
      expect(cell.text.squish).to include("6 total", "2 done", "4 left")
      expect(cell.css("svg.status-bar rect").size).to be >= 4 # track + To Do + In Progress + Done
      expect(doc.css(".tickets-cell").map(&:text).join).to include("No tickets yet")
      expect(empty).to be_present
    end

    it "lists every status with its count for the hover popover (including zero counts)" do
      2.times { make }
      make(task_status: status("Blocked"))
      get projects_path
      cell = Nokogiri::HTML(response.body).css(".tickets-cell").first
      items = JSON.parse(cell["data-popover-items-value"])
      expect(items.map { |i| i["name"] }).to eq([ "To Do", "In Progress", "In Review", "Blocked", "Done" ])
      expect(items.to_h { |i| [ i["name"], i["count"] ] }).to eq("To Do" => 2, "In Progress" => 0, "In Review" => 0, "Blocked" => 1, "Done" => 0)
      expect(cell["data-controller"]).to eq("popover")
      expect(cell["data-popover-title-value"]).to include("Apollo", "3 tickets")
    end

    it "uses flat cards (no shadow) and the full page width" do
      get projects_path
      expect(response.body).to include("card card-flat")
      css = Rails.root.join("app/assets/builds/application.css").read
      expect(css).to match(/\.card-flat\s*\{\s*box-shadow:\s*none/)
      expect(css).to match(/\.page\s*\{[^}]*max-width:\s*none/)
    end

    it "does not count tickets from other projects or organizations" do
      other = in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Other", code: "OTH") }
      in_tenant(org) { 4.times { create(:task, organization: org, project: other) } }
      make
      _o, other_admin = create_org_with("org_admin")
      get projects_path
      apollo = Nokogiri::HTML(response.body).css(".tickets-cell").find { |c| c["aria-label"].include?("Apollo") }
      expect(apollo["aria-label"]).to eq("Apollo: 1 tickets, 0 done, 1 left")
      sign_out admin
      sign_in other_admin
      get projects_path
      expect(response.body).not_to include("Apollo")
    end
  end

  describe "project overview (Jira-style summary)" do
    it "shows the 7-day summary, charts, details, team and recent activity" do
      done = make(task_status: status("Done"))
      in_tenant(org) { done.update_columns(completed_at: 2.days.ago) }
      make(due_date: Date.current - 4, title: "Late one")
      make(due_date: Date.current + 3, title: "Soon one")
      in_tenant(org) { TimeEntry.create!(task: done, user: admin, started_at: 2.hours.ago, ended_at: 1.hour.ago, minutes: 90) }
      Activities::Record.call(trackable: done, action: "commented", user: admin)
      get project_path(project)
      body = response.body
      expect(response).to have_http_status(:ok)
      expect(body).to include("completed", "updated", "created", "due soon", "in the last 7 days", "in the next 7 days")
      expect(body.scan('data-controller="chart"').size).to be >= 4
      expect(body).to include("Status overview", "Priority breakdown", "Created vs resolved", "Types of work", "About this project", "Delivery progress · 1 of 3 tasks done",
                              "Time logged", "1h 30m", "Team", "Recent activity", "Overdue", "Late one", "Due in the next 7 days", "Soon one", "4d")
      expect(body).to include("commented on")
    end

    it "keeps tenant isolation and read access" do
      _o, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      get project_path(project)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "colours the status doughnut with each status's own colour" do
    make
    make(task_status: status("Done"))
    get project_path(project)
    datasets = Nokogiri::HTML(response.body).css("[data-controller=chart]").map { |el| JSON.parse(el["data-chart-datasets-value"]) }
    status_chart = datasets.find { |d| d.first["colorIndexes"] == [ 8, 9, 4, 5, 2 ] } # slate, sky, violet, rose, emerald
    expect(status_chart).to be_present
  end
end
