require "rails_helper"

RSpec.describe "Pull request links on the board", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let!(:pr_status) { in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.create!(name: "PR Created", category: "in_progress", color: "violet", position: 9) } }

  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  before { sign_in admin }

  it "recognises PR-like status names" do
    expect(pr_status.pull_request_stage?).to be(true)
    expect(%w[To\ Do Done In\ Review Blocked].any? { |n| TaskStatus.new(name: n).pull_request_stage? }).to be(false)
    expect(TaskStatus.new(name: "Pull request raised").pull_request_stage?).to be(true)
  end

  it "shows the PR link on the card, as an external link" do
    task = make_task(task_status: pr_status)
    in_tenant(org) { task.pull_requests.create!(url: "https://github.com/acme/web/pull/42", added_by: admin) }
    get project_board_path(project)
    doc = Nokogiri::HTML(response.body)
    link = doc.at_css(".card-prs a.pr-link")
    expect(link["href"]).to eq("https://github.com/acme/web/pull/42")
    expect(link["target"]).to eq("_blank")
    expect(link["rel"]).to include("noopener")
    expect(link.text).to include("acme/web#42")
    expect(doc.at_css(".pr-add")).to be_nil
  end

  it "offers 'Add PR link' on PR-stage cards without a link, with one shared popup" do
    task = make_task(task_status: pr_status)
    other = make_task(title: "Plain", task_status: in_tenant(org) { TaskStatus.find_by!(name: "To Do") })
    get project_board_path(project)
    doc = Nokogiri::HTML(response.body)
    buttons = doc.css("button.pr-add")
    expect(buttons.size).to eq(1)
    expect(buttons.first["data-pr-modal-url-param"]).to eq(task_pull_requests_path(task))
    expect(doc.css("#pr-modal form input[type=url]").size).to eq(1)
    expect(other).to be_present
  end

  it "saves the link from the popup and returns to the board" do
    task = make_task(task_status: pr_status)
    post task_pull_requests_path(task), params: { return_to: "board", pull_request: { url: "https://github.com/acme/web/pull/7" } }
    expect(response).to redirect_to(project_board_path(project))
    expect(flash[:notice]).to include(task.key)
    get project_board_path(project)
    expect(response.body).to include("acme/web#7")
    expect(Nokogiri::HTML(response.body).at_css("button.pr-add")).to be_nil
  end

  it "reports a bad URL back on the board and ignores other return targets" do
    task = make_task(task_status: pr_status)
    post task_pull_requests_path(task), params: { return_to: "board", pull_request: { url: "javascript:alert(1)" } }
    expect(response).to redirect_to(project_board_path(project))
    expect(flash[:alert]).to be_present
    post task_pull_requests_path(task), params: { return_to: "https://evil.example", pull_request: { url: "https://github.com/a/b/pull/1" } }
    expect(response).to redirect_to(task_path(task, anchor: "pull-requests"))
  end

  it "hides the add button from read-only viewers" do
    make_task(task_status: pr_status)
    viewer = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: viewer, role: Role.system("viewer"))
      project.project_memberships.create!(user: viewer, project_role: "viewer")
    end
    sign_out admin
    sign_in viewer
    get project_board_path(project)
    expect(Nokogiri::HTML(response.body).at_css("button.pr-add")).to be_nil
  end

  describe "with CSRF protection on (as in development and production)" do
    around do |example|
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = original
    end

    it "accepts the popup's post with the page-wide token the script fills in, and rejects it without one" do
      task = make_task(task_status: pr_status)
      get project_board_path(project)
      doc = Nokogiri::HTML(response.body)
      page_token = doc.at_css("meta[name='csrf-token']")["content"]
      popup_token = doc.at_css("#pr-modal input[data-pr-modal-target=token]")
      expect(popup_token).to be_present

      post task_pull_requests_path(task), params: { return_to: "board", pull_request: { url: "https://github.com/acme/web/pull/5" } }
      expect(response).to have_http_status(:unprocessable_content).or have_http_status(:redirect)
      expect(in_tenant(org) { task.reload.pull_requests.count }).to eq(0)

      post task_pull_requests_path(task), params: { authenticity_token: page_token, return_to: "board", pull_request: { url: "https://github.com/acme/web/pull/5" } }
      expect(response).to redirect_to(project_board_path(project))
      expect(in_tenant(org) { task.reload.pull_requests.count }).to eq(1)
    end
  end
end
