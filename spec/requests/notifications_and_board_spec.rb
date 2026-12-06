require "rails_helper"

RSpec.describe "Notifications and board", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }

  def user_with(role, project_role: "member", on_project: true)
    u = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u, project_role: project_role) if on_project
    end
    u
  end

  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  def status(name) = in_tenant(org) { TaskStatus.find_by!(name: name) }

  def notifications_for(user, kind = nil)
    in_tenant(org) { Notification.where(recipient_id: user.id).then { |s| kind ? s.where(kind: kind) : s }.to_a }
  end

  describe "notification triggers" do
    let(:dev) { user_with("team_member") }

    it "notifies a new assignee but not the person who assigned" do
      task = make_task
      sign_in admin
      patch task_path(task), params: { task: { assignee_ids: [ dev.id, admin.id ] } }
      expect(notifications_for(dev, "task_assigned").size).to eq(1)
      expect(notifications_for(admin)).to be_empty
    end

    it "notifies watchers of comments, and mentioned users get a mention instead" do
      task = make_task
      mentioned = user_with("team_member")
      in_tenant(org) { task.watch!(dev); task.watch!(mentioned) }
      sign_in admin
      post task_comments_path(task), params: { comment: { body: "ping @#{mentioned.username}" } }
      expect(notifications_for(dev, "comment_added").size).to eq(1)
      expect(notifications_for(mentioned, "mentioned").size).to eq(1)
      expect(notifications_for(mentioned, "comment_added")).to be_empty
      expect(notifications_for(admin)).to be_empty
    end

    it "notifies watchers of status changes" do
      task = make_task
      in_tenant(org) { task.watch!(dev) }
      sign_in admin
      patch move_task_path(task), params: { status_id: status("In Progress").id }, as: :json
      n = notifications_for(dev, "status_changed").first
      expect(n.data["to"]).to eq("In Progress")
      expect(NotificationsHelper.sentence(n)).to include("moved", "In Progress")
    end

    it "never notifies someone who cannot see the task" do
      in_tenant(org) { project.update!(visibility: "private") }
      outsider = user_with("team_member", on_project: false)
      task = make_task
      in_tenant(org) { task.watchers << outsider }
      sign_in admin
      post task_comments_path(task), params: { comment: { body: "secret" } }
      expect(notifications_for(outsider)).to be_empty
    end

    it "queues an email only when the preference is on" do
      task = make_task
      quiet = user_with("team_member")
      quiet.update!(preferences: { "email_task_assigned" => false })
      sign_in admin
      expect { patch task_path(task), params: { task: { assignee_ids: [ quiet.id ] } } }.not_to have_enqueued_job(NotificationEmailJob)
      expect { patch task_path(task), params: { task: { assignee_ids: [ quiet.id, dev.id ] } } }.to have_enqueued_job(NotificationEmailJob).once
    end
  end

  describe "email delivery and reminders" do
    it "delivers once and marks the notification emailed" do
      task = make_task
      dev = user_with("team_member")
      notification = in_tenant(org) { Notifications::Dispatch.call(kind: "task_assigned", task: task, recipients: [ dev ], actor: admin).first }
      expect { NotificationEmailJob.perform_now(notification.id, org.id); NotificationEmailJob.perform_now(notification.id, org.id) }
        .to change { ActionMailer::Base.deliveries.size }.by(1)
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq([ dev.email ])
      expect(mail.subject).to include(task.key)
      expect(mail.body.encoded).to include("/tasks/#{task.id}")
    end

    it "sends due-soon and overdue reminders once per day" do
      dev = user_with("team_member")
      soon = make_task(due_date: Date.current)
      late = make_task(due_date: Date.current - 3)
      done_late = make_task(due_date: Date.current - 3)
      in_tenant(org) { [ soon, late, done_late ].each { |t| t.assignees << dev }; done_late.update!(task_status: status("Done")) }
      in_tenant(org) { Notification.delete_all }

      2.times { DueRemindersJob.perform_now }
      expect(notifications_for(dev, "due_soon").size).to eq(1)
      expect(notifications_for(dev, "overdue").size).to eq(1)
      expect(notifications_for(dev, "overdue").first.task_id).to eq(late.id)
    end
  end

  describe "inbox" do
    it "lists only my notifications, marks read and redirects to the task, and marks all read" do
      task = make_task
      dev = user_with("team_member")
      mine = in_tenant(org) { Notifications::Dispatch.call(kind: "task_assigned", task: task, recipients: [ dev ], actor: admin).first }
      theirs = in_tenant(org) { Notifications::Dispatch.call(kind: "comment_added", task: task, recipients: [ admin ], actor: dev).first }
      sign_in dev
      get notifications_path
      expect(response.body).to include("assigned you")
      expect(response.body).not_to include("commented on")

      patch notification_path(mine)
      expect(response).to redirect_to(task_path(task))
      expect(in_tenant(org) { mine.reload.read_at }).to be_present

      patch notification_path(theirs)
      expect(response).to have_http_status(:not_found)
      expect(in_tenant(org) { theirs.reload.read_at }).to be_nil

      other = in_tenant(org) { Notifications::Dispatch.call(kind: "task_assigned", task: task, recipients: [ dev ], actor: admin).first }
      post mark_all_read_notifications_path
      expect(in_tenant(org) { other.reload.read_at }).to be_present
      expect(in_tenant(org) { theirs.reload.read_at }).to be_nil
    end

    it "shows the unread count in the bell and isolates organizations" do
      task = make_task
      in_tenant(org) { Notifications::Dispatch.call(kind: "task_assigned", task: task, recipients: [ admin ], actor: nil) }
      sign_in admin
      get dashboard_path
      expect(response.body).to include("Notifications (1 unread)")
      _o, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      get dashboard_path
      expect(response.body).to include("Notifications (0 unread)")
    end
  end

  describe "board" do
    before { sign_in admin }

    it "renders a column per status with cards in order" do
      a = make_task(title: "Alpha")
      b = make_task(title: "Bravo", task_status: status("In Progress"))
      get project_board_path(project)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Alpha", "Bravo", "To Do", "In Progress", "Done", 'data-movable="true"')
      expect(a.number).to be < b.number
    end

    it "filters cards" do
      make_task(title: "Alpha")
      make_task(title: "Bravo")
      get project_board_path(project, q: "Bra")
      expect(response.body).to include("Bravo")
      expect(response.body).not_to include("Alpha")
    end

    it "moves cards across columns and reorders within a column" do
      a, b, c = Array.new(3) { make_task }
      doing = status("In Progress")
      [ a, b ].each { |t| patch move_task_path(t), params: { status_id: doing.id, position: 99 }, as: :json }
      expect(response).to have_http_status(:ok)
      patch move_task_path(c), params: { status_id: doing.id, position: 0 }, as: :json
      order = in_tenant(org) { Task.where(task_status_id: doing.id).ordered.pluck(:id) }
      expect(order).to eq([ c.id, a.id, b.id ])
      expect(in_tenant(org) { Task.where(task_status_id: doing.id).ordered.pluck(:position) }).to eq([ 1, 2, 3 ])
      expect(JSON.parse(response.body)).to include("ok" => true, "status" => "In Progress")
    end

    it "refuses to complete a blocked task and leaves it where it was" do
      a, b = make_task, make_task
      in_tenant(org) { TaskDependency.create!(task: a, depends_on: b) }
      patch move_task_path(a), params: { status_id: status("Done").id }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(JSON.parse(response.body)["error"]).to match(/blocked/i)
      expect(in_tenant(org) { a.reload.task_status.name }).to eq("To Do")
      get project_board_path(project)
      expect(response.body).to include("Blocked by unfinished tasks")
    end

    it "supports the no-JavaScript select with a redirect" do
      task = make_task
      patch move_task_path(task), params: { status_id: status("Done").id }
      expect(response).to redirect_to(task_path(task))
      expect(in_tenant(org) { task.reload.done? }).to be(true)
    end

    it "cannot move into another organization's status" do
      task = make_task
      other = create(:organization)
      foreign = in_tenant(other) { TaskStatus.ensure_defaults!; TaskStatus.first }
      patch move_task_path(task), params: { status_id: foreign.id }, as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "board permissions" do
    it "gives viewers a read-only board and rejects their moves" do
      task = make_task
      sign_in user_with("viewer")
      get project_board_path(project)
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('data-movable="true"')
      patch move_task_path(task), params: { status_id: status("Done").id }, as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "lets a member drag only their own cards" do
      dev = user_with("team_member")
      mine = make_task(title: "Mine")
      other = make_task(title: "Theirs")
      in_tenant(org) { mine.assignees << dev }
      sign_in dev
      get project_board_path(project)
      expect(response.body.scan('data-movable="true"').size).to eq(1)
      patch move_task_path(other), params: { status_id: status("Done").id }, as: :json
      expect(response).to have_http_status(:forbidden)
      patch move_task_path(mine), params: { status_id: status("In Progress").id }, as: :json
      expect(response).to have_http_status(:ok)
    end

    it "returns 404 for another organization's board and moves" do
      task = make_task
      _o, other_admin = create_org_with("org_admin")
      sign_in other_admin
      get project_board_path(project)
      expect(response).to have_http_status(:not_found)
      patch move_task_path(task), params: { status_id: 1 }, as: :json
      expect(response).to have_http_status(:not_found)
    end
  end
end
