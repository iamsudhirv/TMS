require "rails_helper"

RSpec.describe "Authentication", type: :request do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }

  it "redirects anonymous visitors to the sign in page for protected pages and shows them the home page at /" do
    get projects_path
    expect(response).to redirect_to(new_user_session_path)
    get root_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Plan, track and", new_registration_path, new_user_session_path)
  end

  it "keeps / as the public home page for signed-in people too, with a way back to /dashboard" do
    sign_in user
    get root_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Plan, track and", "Open dashboard", dashboard_path)
    expect(Nokogiri::HTML(response.body).at_css(".landing-nav").text).to include("Open dashboard").and(satisfy { |t| !t.include?("Get started") })
    get dashboard_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('class="sidebar-brand"').or include("sidebar-brand")
  end

  it "points the logo at the home page and the Dashboard link at /dashboard" do
    sign_in user
    get dashboard_path
    doc = Nokogiri::HTML(response.body)
    expect(doc.at_css("a.sidebar-brand")["href"]).to eq(root_path)
    expect(doc.css(".sidebar a").map { |a| a["href"] }).to include(dashboard_path)
  end

  it "renders the public pages" do
    get new_user_session_path
    expect(response).to have_http_status(:ok)
    get new_registration_path
    expect(response).to have_http_status(:ok)
    get new_user_password_path
    expect(response).to have_http_status(:ok)
  end

  it "signs in with valid credentials and shows the dashboard" do
    post user_session_path, params: { user: { email: user.email, password: "password1234" } }
    expect(response).to redirect_to(dashboard_path)
    follow_redirect!
    expect(response.body).to include(org.name)
  end

  it "rejects invalid credentials" do
    post user_session_path, params: { user: { email: user.email, password: "wrong-password" } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  describe "when the reason for a failed sign-in is shown" do
    around do |example|
      Devise.paranoid = false
      example.run
    ensure
      Devise.paranoid = true
    end

    def failure_message = flash[:alert].presence || response.body

    it "says no account exists for an unknown email" do
      post user_session_path, params: { user: { email: "nobody@example.test", password: "x" * 12 } }
      expect(failure_message).to include("No account found for this email")
    end

    it "says the password is wrong, and warns on the last attempt" do
      post user_session_path, params: { user: { email: user.email, password: "wrong-password" } }
      expect(failure_message).to include("Wrong password")
      8.times { post user_session_path, params: { user: { email: user.email, password: "wrong-password" } } }
      expect(failure_message).to include("one more attempt")
    end

    it "says the account is locked" do
      11.times { post user_session_path, params: { user: { email: user.email, password: "wrong-password" } } }
      expect(failure_message).to include("locked")
    end

    it "says the account was deactivated" do
      Tenant.unscoped { Membership.find_by!(user: user).update_columns(status: "inactive") }
      post user_session_path, params: { user: { email: user.email, password: "password1234" } }
      expect(failure_message).to include("deactivated")
    end
  end

  it "locks the account after repeated failures" do
    10.times { post user_session_path, params: { user: { email: user.email, password: "nope-nope-nope" } } }
    expect(user.reload.access_locked?).to be true
  end

  it "blocks users whose only membership was deactivated" do
    Tenant.unscoped { Membership.find_by!(user: user).update_columns(status: "inactive") }
    post user_session_path, params: { user: { email: user.email, password: "password1234" } }
    get projects_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "blocks access to a suspended organization" do
    org.suspend!
    sign_in user
    get dashboard_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "sends password reset instructions" do
    expect { post user_password_path, params: { user: { email: user.email } } }.to change { ActionMailer::Base.deliveries.size }.by(1)
  end
end

RSpec.describe "Organization registration", type: :request do
  let(:valid_params) do
    { organization: { name: "Initech", industry: "Software", time_zone: "UTC" },
      user: { first_name: "Peter", last_name: "Gibbons", username: "peter", email: "peter@initech.test",
              password: "password1234", password_confirmation: "password1234" } }
  end

  it "registers an organization, signs in its admin and lands on the dashboard" do
    expect { post registrations_path, params: valid_params }.to change(Organization, :count).by(1).and change(User, :count).by(1)
    expect(response).to redirect_to(dashboard_path)
    follow_redirect!
    expect(response.body).to include("Initech")
  end

  it "re-renders with errors for invalid input" do
    valid_params[:user][:email] = ""
    expect { post registrations_path, params: valid_params }.not_to change(Organization, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Email")
  end
end
