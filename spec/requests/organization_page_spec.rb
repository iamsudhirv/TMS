require "rails_helper"

RSpec.describe "Organization page", type: :request do
  let!(:org) { create(:organization, name: "Acme Labs", industry: "Software", description: "We build things.", contact_email: "hello@acme.test", website: "https://acme.test") }
  let!(:admin) { create(:user, first_name: "Ada", last_name: "Admin") }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, status: "active") } }

  def member(role, name)
    u = create(:user, first_name: name, last_name: "Person")
    in_tenant(org) { create(:membership, organization: org, user: u, role: Role.system(role)); project.project_memberships.create!(user: u) }
    u
  end

  describe Organizations::Overview do
    def overview(user = admin, usage: true)
      in_tenant(org) do
        context = PolicyContext.new(user, Membership.find_by!(user_id: user.id))
        described_class.call(organization: org.reload, tasks: TaskPolicy::Scope.new(context, Task).resolve, projects: ProjectPolicy::Scope.new(context, Project).resolve,
                             entries: TimeEntryPolicy::Scope.new(context, TimeEntry).resolve, include_usage: usage)
      end
    end

    it "counts members, roles, projects, tasks and hours" do
      member("team_member", "Dev")
      member("team_member", "Dina")
      member("qa", "Quinn")
      in_tenant(org) do
        TaskStatus.ensure_defaults!
        create(:task, organization: org, project: project, due_date: Date.current - 3)
        create(:task, organization: org, project: project, task_status: TaskStatus.find_by!(name: "Done"))
        Invitation.create!(organization: org, invited_by: admin, role: Role.system("viewer"), email: "new@acme.test")
      end
      o = overview
      expect(o[:members]).to eq(active: 4, inactive: 0, pending: 1)
      expect(o[:roles].to_h { |r| [ r[:label], r[:value] ] }).to include("Developer / Team Member" => 2, "QA / Tester" => 1, "Organization Admin" => 1)
      expect(o[:projects]).to include(total: 1, open: 1)
      expect(o[:tasks]).to include(total: 2, open: 1, overdue: 1, done: 1)
      expect(o[:admins].map { |m| m.user.first_name }).to eq([ "Ada" ])
    end

    it "measures storage on this organization's tasks only, and only when asked" do
      task = in_tenant(org) { create(:task, organization: org, project: project) }
      in_tenant(org) { task.files.attach(io: StringIO.new("x" * 2048), filename: "a.txt", content_type: "text/plain") }
      other = create(:organization)
      other_project = in_tenant(other) { create(:project, organization: other) }
      other_task = in_tenant(other) { create(:task, organization: other, project: other_project) }
      in_tenant(other) { other_task.files.attach(io: StringIO.new("y" * 9999), filename: "b.txt", content_type: "text/plain") }
      expect(overview[:usage]).to include(files: 1, bytes: 2048)
      expect(overview(usage: false)[:usage]).to be_nil
    end

    it "reports profile completeness and the schedule" do
      o = overview
      expect(o[:profile][:percent]).to eq(57) # description, industry, email, website of 7
      expect(o[:profile][:missing]).to eq([ "Logo", "Phone number", "Address" ])
      travel_to(Time.find_zone(org.time_zone).local(2026, 11, 25, 10, 30)) { expect(overview[:schedule][:open_now]).to be(true) } # Wednesday 10:30
      travel_to(Time.find_zone(org.time_zone).local(2026, 11, 28, 10, 30)) { expect(overview[:schedule][:open_now]).to be(false) } # Saturday
      travel_to(Time.find_zone(org.time_zone).local(2026, 11, 25, 22, 0)) { expect(overview[:schedule][:open_now]).to be(false) }
    end
  end

  describe "the page" do
    before { sign_in admin }

    it "shows the profile, numbers, schedule, people, quick links and a completion nudge" do
      member("team_member", "Dev")
      travel_to(Time.find_zone(org.time_zone).local(2026, 11, 25, 10, 30)) { get organization_path } # a Wednesday morning
      body = response.body
      expect(response).to have_http_status(:ok)
      expect(body).to include("Acme Labs", "Software", "On Tasku since", "Invite people", "Edit profile", "Settings",
                              "Members", "Projects", "Open tasks", "Done · 30 days", "Hours · 30 days", "Storage",
                              "About", "We build things.", "hello@acme.test", "acme.test", "Working schedule", "Open now", "Time zone", "Local time", "Date format",
                              "Members by role", "Projects by status", "Complete your profile", "57% complete", "Administrators", "Ada Admin", "Newest members", "Dev Person",
                              "Quick links", "Roles &amp; permissions", "Task settings", "Fonts", "Audit log", "Recent activity")
      expect(body).to include('href="mailto:hello@acme.test"', 'href="https://acme.test"')
      expect(body.scan('data-controller="chart"').size).to eq(2)
    end

    it "only links to web addresses it can trust" do
      in_tenant(org) { org.update_columns(website: "javascript:alert(1)") }
      get organization_path
      expect(response.body).not_to include('href="javascript:')
      expect(response.body).to include("javascript:alert(1)") # shown as plain text, escaped
    end

    it "shows 100% profile completeness without the nudge" do
      in_tenant(org) { org.update!(contact_phone: "+1 555 0100", address: "1 Main St") }
      org.logo.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "logo.png", content_type: "image/png")
      get organization_path
      expect(response.body).not_to include("Complete your profile")
    end
  end

  describe "for people with less access" do
    it "hides admin-only blocks from a team member but still shows the profile and their numbers" do
      dev = member("team_member", "Dev")
      sign_in dev
      get organization_path
      body = response.body
      expect(response).to have_http_status(:ok)
      expect(body).to include("Acme Labs", "Working schedule", "Administrators", "Members by role")
      expect(body).not_to include("Storage", "Edit profile", "Complete your profile", "Recent activity", "Danger zone", "Task settings", "Organization settings")
    end

    it "never shows another organization's data" do
      other_org, other_admin = create_org_with("org_admin", name: "Zeta Corp")
      in_tenant(other_org) { create(:project, organization: other_org, project_manager: other_admin, name: "Zeta secret") }
      get organization_path
      expect(response.body).not_to include("Zeta")
      sign_in other_admin
      get organization_path
      expect(response.body).to include("Zeta Corp")
      expect(response.body).not_to include("Acme Labs", "Ada Admin")
    end
  end

  it "accepts only plain http(s) addresses for links" do
    helper = Class.new { include ApplicationHelper }.new
    expect(helper.safe_external_url("https://acme.test/path?a=1")).to eq("https://acme.test/path?a=1")
    expect(helper.safe_external_url(" http://acme.test ")).to eq("http://acme.test")
    [ "javascript:alert(1)", "data:text/html,hi", "ftp://x.test", "https://user:pw@acme.test", "acme.test", "", nil, "http://", "https://a b.test" ].each do |bad|
      expect(helper.safe_external_url(bad)).to be_nil, "expected #{bad.inspect} to be rejected"
    end
  end

  it "keeps the sidebar's organization switcher styling separate from the page heading" do
    sign_in admin
    get organization_path
    doc = Nokogiri::HTML(response.body)
    expect(doc.at_css("h1.org-title").text).to eq("Acme Labs")
    expect(doc.at_css(".sidebar .org-name")).to be_present
    expect(doc.at_css("h1.org-name")).to be_nil
    expect(Rails.root.join("app/assets/builds/application.css").read).not_to match(/\.org-name\s*\{[^}]*font-size:\s*1\.7rem/)
  end
end
