require "rails_helper"

RSpec.describe "Background exports (Sidekiq)", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, name: "Apollo", code: "APO") } }

  def user_with(role, on_project: true)
    u = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u) if on_project
    end
    u
  end

  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }
  def last_export = Tenant.unscoped { Export.order(:id).last }

  before { sign_in admin }

  it "queues the export, then the job builds the file, notifies and offers a download" do
    make_task(title: "Alpha")
    expect { post exports_path, params: { kind: "tasks", project_id: project.id } }.to have_enqueued_job(ExportJob)
    expect(response).to redirect_to(exports_path)
    export = last_export
    expect(export.status).to eq("queued")

    get export_path(export) # not ready yet
    expect(response).to redirect_to(exports_path)

    perform_enqueued_jobs
    export = Tenant.unscoped { export.reload }
    expect(export).to have_attributes(status: "ready", row_count: 1, filename: "APO-tasks-#{Date.current}.csv")
    expect(export.expires_at).to be > 6.days.from_now

    note = in_tenant(org) { Notification.where(recipient_id: admin.id, kind: "export_ready").first }
    expect(note.data["export_id"]).to eq(export.id)
    expect(NotificationsHelper.sentence(note)).to include("Your export is ready")
    patch notification_path(note)
    expect(response).to redirect_to(exports_path)

    get export_path(export)
    expect(response.headers["Content-Disposition"]).to start_with("attachment")
    expect(response.body).to include("Key,Title", "APO-1,Alpha")
  end

  it "applies the same filters as the task list" do
    make_task(title: "Urgent thing", priority: "critical")
    make_task(title: "Relaxed thing", priority: "low")
    body = run_export("tasks", project_id: project.id, priority: "critical")
    expect(body).to include("Urgent thing")
    expect(body).not_to include("Relaxed thing")
  end

  it "shows the Exports page with live status rows and the export buttons" do
    get exports_path
    expect(response.body).to include("No exports yet", "Export MIS report", "Export all tasks")
    post exports_path, params: { kind: "mis" }
    get exports_path
    expect(response.body).to include("MIS report", "Queued", 'http-equiv="refresh"', "turbo-cable-stream-source")
    perform_enqueued_jobs
    get exports_path
    expect(response.body).to include("Ready", "Download")
    expect(response.body).not_to include('http-equiv="refresh"')
  end

  it "records a failure without leaking internals and keeps working afterwards" do
    allow(Exports::Generate).to receive(:call).and_raise(RuntimeError, "boom: secret detail")
    post exports_path, params: { kind: "mis" }
    perform_enqueued_jobs
    export = Tenant.unscoped { last_export.reload }
    expect(export.status).to eq("failed")
    expect(export.error).to eq("Something went wrong while building the file. Please try again.")
    expect(export.error).not_to include("secret")
    expect(in_tenant(org) { Notification.exists?(kind: "export_failed", recipient_id: admin.id) }).to be(true)
  end

  it "exports with the permissions the person has when the job runs" do
    dev = user_with("team_member")
    sign_out admin
    sign_in dev
    post exports_path, params: { kind: "tasks" }
    in_tenant(org) { Membership.find_by!(user_id: dev.id).update!(status: "inactive") } # access removed before the job runs
    perform_enqueued_jobs
    expect(Tenant.unscoped { last_export.reload.status }).to eq("failed")
  end

  describe "permissions" do
    it "only offers what a role may export" do
      viewer = user_with("viewer")
      sign_out admin
      sign_in viewer
      post exports_path, params: { kind: "mis" }
      expect(response).to have_http_status(:forbidden)
      post exports_path, params: { kind: "timesheet" }
      expect(response).to have_http_status(:forbidden)
      post exports_path, params: { kind: "tasks", project_id: project.id }
      expect(response).to have_http_status(:found)
      post exports_path, params: { kind: "nonsense" }
      expect(response).to have_http_status(:forbidden)
    end

    it "keeps exports private to their owner" do
      pm = user_with("project_manager")
      post exports_path, params: { kind: "mis" }
      perform_enqueued_jobs
      mine = last_export
      sign_out admin
      sign_in pm
      get export_path(mine)
      expect(response).to have_http_status(:not_found)
      delete export_path(mine)
      expect(response).to have_http_status(:not_found)
      get exports_path
      expect(response.body).to include("No exports yet")
    end

    it "refuses another organization's projects and files" do
      other_org, other_admin = create_org_with("org_admin")
      post exports_path, params: { kind: "mis" }
      perform_enqueued_jobs
      mine = last_export
      sign_out admin
      sign_in other_admin
      get export_path(mine)
      expect(response).to have_http_status(:not_found)
      post exports_path, params: { kind: "tasks", project_id: project.id }
      expect(response).to have_http_status(:not_found)
      expect(other_org).to be_present
    end

    it "drops unexpected parameters instead of storing them" do
      post exports_path, params: { kind: "tasks", priority: "high", evil: "<script>", organization_id: 99 }
      expect(last_export.params).to eq("priority" => "high")
    end
  end

  it "limits how many exports can be queued at once" do
    Export::MAX_ACTIVE_PER_USER.times { post exports_path, params: { kind: "mis" } }
    post exports_path, params: { kind: "mis" }
    expect(flash[:alert]).to match(/in progress/)
    expect(Tenant.unscoped { Export.count }).to eq(Export::MAX_ACTIVE_PER_USER)
  end

  it "deletes an export and cleans up expired ones (and their files) daily" do
    post exports_path, params: { kind: "mis" }
    perform_enqueued_jobs
    old = last_export
    delete export_path(old)
    expect(Tenant.unscoped { Export.exists?(old.id) }).to be(false)

    post exports_path, params: { kind: "mis" }
    perform_enqueued_jobs
    stale = last_export
    Tenant.unscoped { stale.update_columns(expires_at: 1.day.ago) }
    expect { ExportCleanupJob.perform_now }.to change { Tenant.unscoped { Export.count } }.by(-1)
    expect(Tenant.unscoped { ActiveStorage::Attachment.where(record_type: "Export", record_id: stale.id).count }).to eq(0)
  end

  it "is scheduled with Sidekiq (queue and cron)" do
    expect(ExportJob.new.queue_name).to eq("default")
    expect(ExportCleanupJob.new.queue_name).to eq("low")
    expect(Rails.root.join("config/initializers/sidekiq.rb").read).to include("ExportCleanupJob")
  end
end
