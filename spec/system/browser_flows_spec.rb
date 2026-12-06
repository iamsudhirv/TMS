require "rails_helper"

RSpec.describe "Real form flows", type: :system do
  def fill_registration
    visit new_registration_path
    fill_in "Organization name", with: "Globex"
    fill_in "Industry", with: "Software"
    fill_in "First name", with: "Hank"
    fill_in "Last name", with: "Scorpio"
    fill_in "Username", with: "hank"
    fill_in "Email", with: "hank@globex.test"
    fill_in "user_password", with: "password1234"
    fill_in "Confirm password", with: "password1234"
    click_button "Create organization"
  end

  it "registers an organization through the form and signs in" do
    fill_registration
    expect(page).to have_content("Your organization is ready")
    expect(page).to have_content("Welcome, Hank")
    expect(Organization.find_by!(name: "Globex").slug).to be_present
  end

  it "re-renders the registration form with errors" do
    visit new_registration_path
    fill_in "Organization name", with: "Broken"
    fill_in "First name", with: "A"
    fill_in "Last name", with: "B"
    fill_in "Username", with: "ab"
    fill_in "Email", with: "not-an-email"
    fill_in "user_password", with: "password1234"
    fill_in "Confirm password", with: "different1234"
    click_button "Create organization"
    expect(page).to have_content("Please fix the following")
  end

  it "takes a user from registration to a commented task" do
    fill_registration

    click_link "New project", match: :first if page.has_link?("New project")
    visit new_project_path
    fill_in "Name", with: "Apollo"
    fill_in "Code", with: "apo"
    click_button "Create Project"
    expect(page).to have_content("Project APO created")

    visit new_project_task_path(Project.unscoped.find_by!(code: "APO"))
    fill_in "Title", with: "Build the rocket"
    fill_in "Description", with: "Needs fuel"
    select "High", from: "Priority"
    click_button "Create Task"
    expect(page).to have_content("APO-1 created")
    expect(page).to have_content("Build the rocket")

    fill_in "comment_body", with: "First comment"
    click_button "Comment"
    expect(page).to have_content("First comment")

    fill_in "subtask_title", with: "Fuel tank"
    click_button "Create"
    expect(page).to have_content("APO-2")

    fill_in "time_entry_duration", with: "1h 30m"
    click_button "Log time"
    expect(page).to have_content("1h 30m")

    visit search_path(q: "rocket")
    expect(page).to have_content("Build the rocket")
  end

  it "lets an invited person accept through the form" do
    org, admin = create_org_with("org_admin")
    invitation, token = nil
    in_tenant(org) do
      Current.user = admin
      result = Invitations::Create.call(organization: org, invited_by: admin, email: "new@globex.test", role: Role.system("team_member"))
      invitation = result.invitation
      token = invitation.token
    end
    visit invitation_acceptance_path(token: token)
    fill_in "First name", with: "Nia"
    fill_in "Last name", with: "New"
    fill_in "Username", with: "nia"
    fill_in "user_password", with: "password1234"
    fill_in "Confirm", with: "password1234"
    click_button "Create account & join"
    expect(page).to have_content("Welcome, Nia")
    expect(invitation).to be_present
  end

  it "signs in and out with the Devise form" do
    org, user = create_org_with("org_admin")
    visit new_user_session_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "password1234"
    click_button "Sign in"
    expect(page).to have_content("Welcome, #{user.first_name}")
    expect(org).to be_present
  end
end
