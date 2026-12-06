require "rails_helper"

RSpec.describe "Organization settings: company data, formats, defaults and rules", type: :request do
  let!(:org) { create(:organization, name: "Acme Labs") }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, budget: 1_250_000) } }

  def save_settings(attrs) = patch(organizations_settings_path, params: { organization: attrs })
  def settings = org.reload.settings

  before { sign_in admin }

  describe "the form" do
    it "is organised in cards with every new field and a live summary" do
      get edit_organizations_settings_path
      doc = Nokogiri::HTML(response.body)
      expect(doc.css(".form-section-title").map { |h| h.text.squish }).to include("Company details", "Regional formats", "Working schedule", "Work defaults & rules", "Notifications & data", "Right now", "What these affect")
      %w[legal_name tax_id registration_number company_size founded_year fiscal_year_start_month support_email time_format week_start currency
         default_task_priority default_project_visibility require_due_date require_hours_required due_reminders export_retention_days].each do |field|
        expect(doc.at_css("[name='organization[#{field}]']")).to be_present, "missing field #{field}"
      end
      expect(doc.at_css("select#organization_currency option[selected]").text).to include("USD")
    end

    it "is only for people who manage organization settings" do
      dev = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: dev, role: Role.system("team_member")) }
      sign_out admin
      sign_in dev
      get edit_organizations_settings_path
      expect(response).to have_http_status(:forbidden)
      save_settings(currency: "INR")
      expect(response).to have_http_status(:forbidden)
      expect(settings["currency"]).to be_nil
    end
  end

  describe "saving" do
    let(:valid) do
      { legal_name: "Acme Labs Private Limited", tax_id: "27AAAAA0000A1Z5", registration_number: "U72900MH2018PTC123456", company_size: "51–200", founded_year: "2018",
        fiscal_year_start_month: "4", support_email: "billing@acme.test", time_format: "12", currency: "INR", week_start: "0", default_task_priority: "high",
        default_project_visibility: "private", require_due_date: "true", require_hours_required: "false", due_reminders: "false", export_retention_days: "3" }
    end

    it "stores typed values and shows the company details on the Organization page" do
      save_settings(valid)
      expect(response).to redirect_to(edit_organizations_settings_path)
      expect(settings).to include("legal_name" => "Acme Labs Private Limited", "founded_year" => 2018, "fiscal_year_start_month" => 4, "week_start" => 0, "export_retention_days" => 3,
                                  "require_due_date" => true, "require_hours_required" => false, "due_reminders" => false, "currency" => "INR")
      get organization_path
      expect(response.body).to include("Company details", "Acme Labs Private Limited", "27AAAAA0000A1Z5", "51–200 people", "2018", "April", "billing@acme.test", "INR (₹)", "Sunday")
    end

    it "keeps other stored settings such as the default font" do
      org.update!(settings: org.settings.merge("default_font" => "outfit"))
      save_settings(currency: "EUR")
      expect(settings).to include("default_font" => "outfit", "currency" => "EUR")
    end

    it "rejects invalid values with clear errors" do
      [ { currency: "XXX" }, { week_start: "3" }, { founded_year: "1700" }, { founded_year: "abc" }, { fiscal_year_start_month: "13" }, { support_email: "nope" },
        { company_size: "huge" }, { tax_id: "<script>" }, { time_format: "13" }, { default_task_priority: "urgent" }, { default_project_visibility: "secret" },
        { export_retention_days: "0" }, { export_retention_days: "99" }, { legal_name: "x" * 200 } ].each do |bad|
        save_settings(bad)
        expect(response).to have_http_status(:unprocessable_content), "expected #{bad} to be rejected"
      end
      expect(settings.except("default_font")).to be_empty
    end

    it "treats blanks as 'not set' so defaults apply" do
      save_settings(valid)
      save_settings(currency: "", week_start: "", company_size: "", founded_year: "", legal_name: "", export_retention_days: "")
      reloaded = org.reload
      expect(reloaded.currency_code).to eq("USD")
      expect(reloaded.week_start_day).to eq(1)
      expect(reloaded.retention_days).to eq(7)
      expect(reloaded.legal_name).to be_nil
      expect(reloaded.founded_year).to be_nil
    end
  end

  describe "what the settings change" do
    it "starts calendars and timesheet weeks on the chosen day, for this organization only" do
      get calendar_path
      expect(Nokogiri::HTML(response.body).css(".calendar-dow").first.text).to eq("Mon")
      save_settings(week_start: "0")
      get calendar_path
      expect(Nokogiri::HTML(response.body).css(".calendar-dow").map(&:text).first(2)).to eq(%w[Sun Mon])
      sign_out admin
      _o, other_admin = create_org_with("org_admin")
      sign_in other_admin
      get calendar_path
      expect(Nokogiri::HTML(response.body).css(".calendar-dow").first.text).to eq("Mon") # no leak between organizations or requests
      expect(Date.beginning_of_week).to eq(:monday)
    end

    it "week start moves the timesheet week" do
      save_settings(week_start: "0")
      wednesday = Date.new(2026, 11, 25)
      travel_to(wednesday) { get timesheet_path }
      expect(response.body).to include("22 Nov – 28 Nov 2026") # the Sunday before, through the Saturday
    end

    it "shows budgets with the organization's currency" do
      save_settings(currency: "INR")
      get project_path(project)
      expect(response.body).to include("₹1,250,000")
      get edit_project_path(project)
      expect(response.body).to include("Budget (INR)")
    end

    it "pre-fills new tasks and projects from the defaults" do
      save_settings(default_task_priority: "critical", default_project_visibility: "private")
      get new_project_task_path(project)
      expect(Nokogiri::HTML(response.body).css("select#task_priority option[selected]").map(&:text)).to eq([ "Critical" ])
      get new_project_path
      expect(Nokogiri::HTML(response.body).css("select#project_visibility option[selected]").map { |o| o["value"] }).to eq([ "private" ])
    end

    it "enforces 'require due date' and 'require hours' on the task form only" do
      save_settings(require_due_date: "true", require_hours_required: "true")
      post project_tasks_path(project), params: { task: { title: "Needs data" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Due date is required by your organization", "Hours required is required by your organization")
      post project_tasks_path(project), params: { task: { title: "Complete", due_date: Date.tomorrow.to_s, hours_required: "2" } }
      expect(Tenant.unscoped { Task.exists?(title: "Complete") }).to be(true)

      task = Tenant.unscoped { Task.find_by!(title: "Complete") }
      post task_subtasks_path(task), params: { task: { title: "Sub" } } # subtasks and edits are not blocked by the form rule
      expect(Tenant.unscoped { Task.exists?(title: "Sub") }).to be(true)
      patch task_path(task), params: { task: { due_date: "", hours_required: "" } }
      expect(response).to redirect_to(task_path(task))

      save_settings(require_due_date: "false", require_hours_required: "false")
      post project_tasks_path(project), params: { task: { title: "Free again" } }
      expect(Tenant.unscoped { Task.exists?(title: "Free again") }).to be(true)
    end

    it "skips due reminders for organizations that switched them off" do
      dev = create(:user)
      in_tenant(org) do
        create(:membership, organization: org, user: dev, role: Role.system("team_member"))
        project.project_memberships.create!(user: dev)
        task = create(:task, organization: org, project: project, due_date: Date.current - 2)
        task.assignees << dev
        Notification.delete_all
      end
      save_settings(due_reminders: "false")
      DueRemindersJob.perform_now
      expect(in_tenant(org) { Notification.where(kind: "overdue").count }).to eq(0)
      save_settings(due_reminders: "true")
      DueRemindersJob.perform_now
      expect(in_tenant(org) { Notification.where(kind: "overdue").count }).to eq(1)
    end

    it "keeps exports for the configured number of days" do
      save_settings(export_retention_days: "3")
      get exports_path
      expect(response.body).to include("stay for 3 days")
      post exports_path, params: { kind: "mis" }
      perform_enqueued_jobs
      export = Tenant.unscoped { Export.order(:id).last }
      expect(export.expires_at).to be_within(1.minute).of(3.days.from_now)
    end

    it "shows local times in the chosen format" do
      travel_to(Time.find_zone(org.time_zone).local(2026, 11, 25, 15, 5)) do
        sign_out admin
        sign_in admin # a fresh session at the pretend time
        save_settings(time_format: "12")
        get organization_path
        expect(response.body).to include("3:05 PM")
        save_settings(time_format: "24")
        get organization_path
        expect(response.body).to include("15:05")
      end
    end
  end

  it "never lets one organization's settings show up in another" do
    save_settings(currency: "INR", legal_name: "Acme Labs Private Limited")
    other_org, other_admin = create_org_with("org_admin")
    in_tenant(other_org) { create(:project, organization: other_org, project_manager: other_admin, budget: 500) }
    sign_out admin
    sign_in other_admin
    get organization_path
    expect(response.body).not_to include("Acme Labs Private Limited")
    expect(response.body).to include("USD (")
  end

  describe "the profile edit page shows the same information as the Organization page" do
    it "has company details fields, saves them and mirrors regional/schedule values" do
      save_settings(currency: "INR", week_start: "0", time_format: "12", require_due_date: "true", export_retention_days: "5")
      get edit_organization_path
      doc = Nokogiri::HTML(response.body)
      expect(doc.css(".form-section-title").map { |h| h.text.squish }).to include("Basics", "Contact & location", "Company details", "Regional & schedule", "Defaults & rules")
      %w[name industry description contact_email contact_phone website address legal_name tax_id registration_number company_size founded_year fiscal_year_start_month support_email].each do |field|
        expect(doc.at_css("[name='organization[#{field}]']")).to be_present, "missing #{field}"
      end
      expect(response.body).to include("INR (₹)", "Sunday", "12-hour", "Required", "5 days")

      patch organization_path, params: { organization: { legal_name: "Acme Labs Pvt Ltd", tax_id: "GST-123", company_size: "11–50", founded_year: "2019", fiscal_year_start_month: "4", support_email: "help@acme.test" } }
      expect(response).to redirect_to(organization_path)
      get organization_path
      expect(response.body).to include("Acme Labs Pvt Ltd", "GST-123", "11–50 people", "2019", "April", "help@acme.test")
    end

    it "rejects bad company details on the profile form too" do
      patch organization_path, params: { organization: { founded_year: "1500", support_email: "nope", tax_id: "<script>" } }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
