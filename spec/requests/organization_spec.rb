require "rails_helper"

RSpec.describe "Organization profile and settings", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }

  before do
    in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) }
    sign_in admin
  end

  it "shows and updates the profile" do
    get organization_path
    expect(response).to have_http_status(:ok)
    patch organization_path, params: { organization: { name: "New Name", industry: "Retail", contact_email: "hello@new.test" } }
    expect(response).to redirect_to(organization_path)
    expect(org.reload).to have_attributes(name: "New Name", industry: "Retail")
  end

  it "validates the profile" do
    patch organization_path, params: { organization: { name: "" } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "saves settings: time zone, date format, working days and hours" do
    patch organizations_settings_path, params: { organization: { time_zone: "Mumbai", date_format: "%Y-%m-%d", working_days: [ "", "1", "2", "3" ],
                                                                  working_hours_start: "08:30", working_hours_end: "16:30" } }
    expect(response).to redirect_to(edit_organizations_settings_path)
    expect(org.reload).to have_attributes(time_zone: "Mumbai", date_format: "%Y-%m-%d", working_days: [ 1, 2, 3 ])
  end

  it "rejects unsupported date formats" do
    patch organizations_settings_path, params: { organization: { date_format: "%s; DROP" } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "does not let an org admin suspend the organization (platform-only)" do
    patch suspend_organization_path
    expect(response).to have_http_status(:forbidden)
  end

  it "lets a platform admin suspend and reactivate" do
    root = create(:user, super_admin: true)
    sign_out admin
    sign_in root
    post switch_organization_path(org.slug)
    patch suspend_organization_path
    expect(org.reload).to be_suspended
    org.reactivate!
    expect(org.reload).to be_active
  end

  it "soft-deletes the organization" do
    delete organization_path
    expect(org.reload.status).to eq("deleted")
    expect(Organization.active).not_to include(org)
  end

  it "renders profile, preferences and audit log pages" do
    get profile_path
    expect(response).to have_http_status(:ok)
    get edit_profile_path
    expect(response).to have_http_status(:ok)
    get edit_preferences_path
    expect(response).to have_http_status(:ok)
    get activity_logs_path
    expect(response).to have_http_status(:ok)
    get new_invitation_path
    expect(response).to have_http_status(:ok)
    get new_role_path
    expect(response).to have_http_status(:ok)
    get edit_organization_path
    expect(response).to have_http_status(:ok)
    get edit_organizations_settings_path
    expect(response).to have_http_status(:ok)
  end

  it "updates preferences and profile" do
    patch preferences_path, params: { user: { time_zone: "UTC" }, preferences: { email_comments: "1" } }
    expect(admin.reload.preference("email_comments")).to be true
    expect(admin.preference("email_mentions")).to be false
    patch profile_path, params: { user: { first_name: "Changed", department: "Eng" } }
    expect(admin.reload).to have_attributes(first_name: "Changed", department: "Eng")
  end

  it "changes the password only with the correct current password" do
    patch password_change_path, params: { user: { current_password: "wrong", password: "newpassword123", password_confirmation: "newpassword123" } }
    expect(response).to have_http_status(:unprocessable_content)
    patch password_change_path, params: { user: { current_password: "password1234", password: "newpassword123", password_confirmation: "newpassword123" } }
    expect(response).to redirect_to(profile_path)
  end
end
