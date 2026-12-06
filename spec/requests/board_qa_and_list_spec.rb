require "rails_helper"

RSpec.describe "Board: Ready for QA prompt and list view", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "ABC") } }
  let!(:task) { in_tenant(org) { create(:task, organization: org, project: project, title: "Ship login", hours_required: 5) } }
  let(:ready) { in_tenant(org) { TaskStatus.ready_for_qa! } }

  before { sign_in admin }

  describe "moving into Ready for QA" do
    it "asks for a QA member (JSON) when nobody is assigned" do
      patch move_task_path(task), params: { status_id: ready.id }, as: :json
      body = response.parsed_body
      expect(body).to include("ok" => true, "needs_qa" => true, "qa_url" => assign_task_qa_path(task))
    end

    it "does not ask when QA is already assigned or the column is another one" do
      in_tenant(org) { task.update!(qa_assignee: admin) }
      patch move_task_path(task), params: { status_id: ready.id }, as: :json
      expect(response.parsed_body["needs_qa"]).to be(false)
      in_progress = in_tenant(org) { TaskStatus.find_by!(name: "In Progress") }
      patch move_task_path(task), params: { status_id: in_progress.id }, as: :json
      expect(response.parsed_body["needs_qa"]).to be(false)
    end

    it "opens the Assign QA popup after the Move to select reloads the board" do
      patch move_task_path(task), params: { status_id: ready.id }
      get project_board_path(project)
      expect(response.body).to include('data-qa-modal-open-url-value="' + assign_task_qa_path(task))
    end

    it "shows 'No QA assigned' on the card until someone is assigned, then drops it" do
      in_tenant(org) { task.update!(task_status: ready) }
      get project_board_path(project)
      expect(response.body).to include("No QA assigned", "Assign QA", assign_task_qa_path(task))
      post assign_task_qa_path(task), params: { qa_assignee_id: admin.id }
      get project_board_path(project)
      card = Nokogiri::HTML(response.body).css(".board-card").find { |c| c.text.include?("Ship login") }
      expect(card.text).not_to include("No QA assigned")
    end

    it "shows the chip as plain text to people who cannot assign QA" do
      viewer = create(:user)
      in_tenant(org) do
        create(:membership, organization: org, user: viewer, role: Role.system("viewer"))
        project.project_memberships.create!(user: viewer)
        task.update!(task_status: ready)
      end
      sign_out admin
      sign_in viewer
      get project_board_path(project)
      expect(response.body).to include("No QA assigned")
      expect(response.body).not_to include("qa-modal#open")
    end
  end

  describe "list view" do
    it "shows the default columns, and only the columns that were picked" do
      get project_board_path(project, view: "list")
      expect(response.body).to include("Ship login", "<th>Priority</th>", "<th>Hours required</th>")
      expect(response.body).not_to include("<th>Reporter</th>")
      get project_board_path(project, view: "list", cols: [ "", "reporter", "logged", "qa" ])
      expect(response.body).to include("<th>Reporter</th>", "<th>Hours logged</th>", "<th>QA</th>")
      expect(response.body).not_to include("<th>Priority</th>")
    end

    it "remembers the chosen columns for the next visit" do
      get project_board_path(project, view: "list", cols: [ "", "sprint", "labels" ])
      get project_board_path(project, view: "list")
      expect(response.body).to include("<th>Sprint</th>", "<th>Labels</th>")
      expect(response.body).not_to include("<th>Priority</th>")
      get project_board_path(project, view: "list", cols: [ "" ])
      expect(response.body).not_to include("<th>Sprint</th>")
    end

    it "applies the board filters, logs hours, and offers a Board/List switch and the column picker" do
      other = in_tenant(org) { create(:task, organization: org, project: project, title: "Other work") }
      in_tenant(org) { task.assignees << admin; task.time_entries.create!(user: admin, started_at: 2.hours.ago, ended_at: Time.current, minutes: 90) }
      get project_board_path(project, view: "list", assignees: [ admin.id ], cols: [ "", "logged" ])
      expect(response.body).to include("Ship login", "1.5h", "Columns (1)", "Board layout")
      expect(response.body).not_to include(other.title)
    end

    it "renders every optional column without errors" do
      in_tenant(org) { task.update!(task_status: ready, sprint: create(:sprint, organization: org, project: project)) } if FactoryBot.factories.registered?(:sprint)
      get project_board_path(project, view: "list", cols: [ "" ] + Boards::ListColumns::ALL.keys)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("No QA assigned") if in_tenant(org) { task.reload.task_status.ready_for_qa? }
    end
  end
end
