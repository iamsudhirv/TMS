require "rails_helper"

RSpec.describe "Effort page: team performance scorecard", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let!(:dev) do
    user = create(:user, first_name: "Dina", last_name: "Dev")
    in_tenant(org) do
      create(:membership, organization: org, user: user, role: Role.system("team_member"))
      project.project_memberships.create!(user: user)
      TaskStatus.ensure_defaults!
      4.times { create(:task, organization: org, project: project, assignees: [ user ], task_status: TaskStatus.completed, due_date: 3.days.ago.to_date).update_columns(completed_at: 4.days.ago) }
    end
    user
  end

  before { sign_in admin }

  it "shows the scorecard, recommendations and the 'how it works' note to people who can see everyone's work" do
    get effort_report_path
    expect(response.body).to include("Team performance &amp; recommendations", "Scorecard", "Recommended increments", "Needs attention", "How the score is calculated", "Dina Dev", "Download CSV")
    row = Nokogiri::HTML(response.body).css(".perf-table tbody tr").find { |r| r.text.include?("Dina Dev") }
    expect(row.text.squish).to include("100%").and include("Recommend for promotion").or include("Consider for next cycle")
  end

  it "downloads the scorecard as CSV, with spreadsheet formulas neutralised" do
    get effort_report_path(format: :csv)
    expect(response.media_type).to eq("text/csv")
    expect(response.body).to include("Member,Assigned,Done", "Dina Dev")
    in_tenant(org) { dev.update!(first_name: "=cmd") }
    get effort_report_path(format: :csv)
    expect(response.body).to include("'=cmd")
  end

  it "keeps ratings away from members who may only see their own time" do
    lead = create(:user)
    in_tenant(org) { create(:membership, organization: org, user: lead, role: Role.system("team_lead")) } # may open reports, but only sees their own time
    sign_out admin
    sign_in lead
    get effort_report_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Team performance &amp; recommendations")
    get effort_report_path(format: :csv)
    expect(response).to have_http_status(:forbidden)
  end

  it "draws the charts: hours by person and per day, score, rating mix, ticket states and overdue" do
    in_tenant(org) { TimeEntry.create!(organization: org, task: Task.where(project_id: project.id).first, user: dev, started_at: 1.day.ago, ended_at: 1.day.ago + 1.hour, minutes: 60, source: "manual", phase: "dev") }
    get effort_report_path
    doc = Nokogiri::HTML(response.body)
    titles = doc.css(".card-header").map { |h| h.text.squish }
    expect(titles).to include(a_string_starting_with("Hours by person"), "Hours per day", a_string_starting_with("Score by member"), "Members by rating", "Assigned tickets by state")
    expect(doc.css("#effort-charts [data-controller=chart]").size).to eq(2)
    expect(doc.css("#performance-charts [data-controller=chart]").size).to be >= 3 # a chart with nothing to draw (no one overdue here) says so instead of showing an empty frame
    per_day = JSON.parse(doc.at_css("#effort-charts [data-controller=chart]")["data-chart-labels-value"])
    expect(per_day).not_to be_empty
  end
end
