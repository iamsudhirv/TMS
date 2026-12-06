require "rails_helper"

RSpec.describe "Editor, hours required and board card details", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "ABC") } }
  let!(:task) { in_tenant(org) { create(:task, organization: org, project: project, title: "Ship login", hours_required: 8, start_date: Date.new(Date.current.year, 3, 4), due_date: Date.new(Date.current.year, 3, 20)) } }

  before { sign_in admin }

  describe "Jira-style editor" do
    it "shows a formatting toolbar with Write/Preview on comments and the description" do
      get task_path(task)
      doc = Nokogiri::HTML(response.body)
      editors = doc.css('[data-controller="editor"]')
      expect(editors.size).to be >= 2 # description + new comment
      toolbar = editors.last.at_css('[data-editor-target="toolbar"]')
      labels = toolbar.css("button").map { |b| b["aria-label"] }
      expect(labels).to include("Bold", "Italic", "Strikethrough", "Bulleted list", "Numbered list", "Quote", "Inline code", "Code block", "Link", "Mention")
      expect(editors.last.css(".ed-tab").map(&:text)).to eq(%w[Write Preview])
      expect(editors.last["data-editor-preview-url-value"]).to eq("/markdown_preview")
      expect(doc.at_css("textarea#comment_body")).to be_present
      expect(doc.at_css("textarea#task_description")).to be_present
    end

    it "previews with the same safe renderer" do
      post markdown_preview_path, params: { text: "**hi** <script>alert(1)</script> @dev1" }, as: :json
      html = JSON.parse(response.body)["html"]
      expect(html).to include("<strong>hi</strong>", 'class="mention"')
      expect(html).not_to include("<script")
    end

    it "requires a signed-in user for previews" do
      sign_out admin
      post markdown_preview_path, params: { text: "x" }, as: :json
      expect(response).to have_http_status(:unauthorized).or have_http_status(:found)
    end

    it "stores Markdown in comments and shows it formatted" do
      post task_comments_path(task), params: { comment: { body: "Done with **login**:\n\n- tests\n- docs\n\nSee https://example.com" } }
      get task_path(task)
      expect(response.body).to include("<strong>login</strong>", "<li>tests</li>", 'class="link-chip"')
    end

    it "renders the description as Markdown too" do
      patch task_path(task), params: { task: { description: "## Plan\n\n1. one\n2. two" } }
      get task_path(task)
      expect(response.body).to include("<h2>Plan</h2>", "<ol>")
    end
  end

  describe "hours required" do
    it "is saved from the sidebar and rejects negative values" do
      patch task_path(task), params: { task: { hours_required: "12.5" } }
      expect(in_tenant(org) { task.reload.hours_required.to_f }).to eq(12.5)
      patch task_path(task), params: { task: { hours_required: "-3" } }
      expect(response).to have_http_status(:unprocessable_content)
      get task_path(task)
      expect(response.body).to include("Hours required", "12h 30m")
    end

    it "appears in the task list and in the CSV export" do
      get project_tasks_path(project)
      expect(response.body).to include("Hours", "8h")
      expect(run_export("tasks", project_id: project.id)).to include("Hours required", ",8.0,")
    end

    it "is copied when a task is duplicated" do
      post duplicate_task_path(task)
      copy = Tenant.unscoped { Task.where("title LIKE 'Copy of%'").first }
      expect(copy.hours_required.to_f).to eq(8.0)
    end
  end

  describe "board cards" do
    it "show hours required, start → end dates, assignee, reporter and labels" do
      dev = create(:user, first_name: "Dina", last_name: "Dev")
      label = nil
      in_tenant(org) do
        create(:membership, organization: org, user: dev, role: Role.system("team_member"))
        project.project_memberships.create!(user: dev)
        label = create(:label, organization: org, name: "backend")
        task.assignees << dev
        task.labels << label
        create(:task, organization: org, project: project, title: "No estimate yet")
      end
      get project_board_path(project)
      body = response.body
      card = Nokogiri::HTML(body).css(".board-card").find { |c| c.text.include?("Ship login") }
      expect(card.at_css(".meta-hours").text.squish).to eq("8h")
      expect(card.at_css(".meta-dates").text.squish).to eq("04 Mar → 20 Mar")
      expect(card.at_css(".person[title^=Assignee]").text).to include("Dina")
      expect(card.at_css(".reporter")["title"]).to eq("Reporter: #{admin.full_name}")
      expect(card.at_css(".card-labels").text).to include("backend")
      other = Nokogiri::HTML(body).css(".board-card").find { |c| c.text.include?("No estimate yet") }
      expect(other.at_css(".meta-hours").text.squish).to eq("— h")
      expect(other.text).to include("Unassigned")
    end
  end

  describe "member filter" do
    it "lists every project member and filters cards by assignee or unassigned" do
      dev = create(:user, first_name: "Dina", last_name: "Dev")
      in_tenant(org) do
        create(:membership, organization: org, user: dev, role: Role.system("team_member"))
        project.project_memberships.create!(user: dev)
        task.assignees << dev
        create(:task, organization: org, project: project, title: "Nobody owns this")
      end
      titles = ->(params) { get project_board_path(project, params); Nokogiri::HTML(response.body).css(".board-card").map { |c| c.text } }
      get project_board_path(project)
      expect(response.body).to include("All members", "Dina Dev", "Unassigned")
      expect(titles.call(assignee: dev.id).join).to include("Ship login")
      expect(titles.call(assignee: dev.id).join).not_to include("Nobody owns this")
      expect(titles.call(assignee: "none").join).to include("Nobody owns this")
      expect(titles.call(assignee: "none").join).not_to include("Ship login")
      both = titles.call(assignees: [ dev.id, "none" ]).join
      expect(both).to include("Ship login", "Nobody owns this")
      expect(titles.call(assignees: [ admin.id ]).join).not_to include("Ship login")
    end
  end
end
