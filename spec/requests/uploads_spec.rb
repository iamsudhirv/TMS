require "rails_helper"

RSpec.describe "Background uploads", type: :request do
  include ActiveJob::TestHelper

  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }

  # 1x1 PNG
  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")

  def png(name = "logo.png") = Rack::Test::UploadedFile.new(StringIO.new(PNG), "image/png", original_filename: name)

  before { sign_in admin }

  it "attaches an organization logo through Sidekiq, not in the request" do
    expect { patch organization_path, params: { organization: { name: org.name, logo: png } } }.to have_enqueued_job(AttachUploadJob)
    expect(flash[:notice]).to match(/logo is being processed/)
    expect(Organization.find(org.id).logo).not_to be_attached
    get organization_path
    expect(response.body).to include("New logo is being processed")

    perform_enqueued_jobs
    expect(Organization.find(org.id).logo).to be_attached
    get organization_path
    expect(response.body).to include("org-logo").and include("#{org.name} logo")
    expect(response.body).not_to include("being processed")
  end

  it "attaches a profile picture the same way" do
    patch profile_path, params: { user: { first_name: "Asha", avatar: png("me.png") } }
    expect(admin.reload.avatar).not_to be_attached
    perform_enqueued_jobs
    expect(admin.reload.avatar).to be_attached
  end

  it "attaches a project logo and rejects a non-image renamed to .png" do
    project = in_tenant(org) { create(:project, organization: org, project_manager: admin) }
    patch project_path(project), params: { project: { name: project.name, logo: png("p.png") } }
    perform_enqueued_jobs
    expect(Tenant.unscoped { Project.find(project.id) }.logo).to be_attached

    fake = Rack::Test::UploadedFile.new(StringIO.new("MZ\x90\x00\x03"), "image/png", original_filename: "bad.png")
    patch project_path(project), params: { project: { name: project.name, logo: fake } }
    perform_enqueued_jobs
    expect(Tenant.unscoped { Upload.order(:id).last }).to be_failed
  end

  it "rejects oversized or wrong-extension images before queueing" do
    exe = Rack::Test::UploadedFile.new(StringIO.new("x"), "image/png", original_filename: "logo.exe")
    expect { patch organization_path, params: { organization: { name: org.name, logo: exe } } }.not_to have_enqueued_job(AttachUploadJob)
    expect(flash[:alert]).to match(/not an allowed file type/)
  end

  it "fails uploads stuck in the queue" do
    upload = in_tenant(org) { Upload.create!(user: admin, target_type: "Organization", target_id: org.id, attachment_name: "logo", filename: "a.png") }
    Upload.unscoped.where(id: upload.id).update_all(created_at: 2.days.ago)
    UploadCleanupJob.perform_now
    expect(Tenant.unscoped { Upload.find(upload.id) }).to be_failed
  end

  it "purges stale finished uploads" do
    upload = in_tenant(org) { Upload.create!(user: admin, target_type: "Organization", target_id: org.id, attachment_name: "logo", filename: "a.png", status: "failed") }
    Upload.unscoped.where(id: upload.id).update_all(created_at: 3.days.ago, finished_at: 3.days.ago)
    UploadCleanupJob.perform_now
    expect(Tenant.unscoped { Upload.exists?(upload.id) }).to be(false)
  end
end
