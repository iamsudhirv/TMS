require "rails_helper"

RSpec.describe "Tasks", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }


  def user_with(role, org: self.org, on_project: true, project_role: "member")
    u = create(:user)
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u, project_role: project_role) if on_project && org == self.org
    end
    u
  end

  def make_task(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  def find_task(title) = Tenant.unscoped { Task.find_by!(title: title) }

  describe "as admin" do
    before { sign_in admin }

    it "creates, shows, lists, edits, duplicates and deletes a task" do
      in_tenant(org) { TaskStatus.ensure_defaults! }
      label = in_tenant(org) { create(:label, organization: org) }
      post project_tasks_path(project), params: { task: { title: "Ship it", description: "Do it", priority: "high", task_type: "bug",
                                                          assignee_ids: [ admin.id ], label_ids: [ label.id ], due_date: Date.tomorrow } }
      task = find_task("Ship it")
      expect(response).to redirect_to(task_path(task))
      expect(task).to have_attributes(organization_id: org.id, reporter_id: admin.id, number: 1, priority: "high")
      expect(in_tenant(org) { task.assignees.to_a }).to eq([ admin ])

      get task_path(task)
      expect(response.body).to include("Ship it", "#{project.code}-1")
      get project_tasks_path(project)
      expect(response.body).to include("Ship it")
      get project_tasks_path(project, q: "nothing-matches")
      expect(response.body).not_to include("Ship it")
      get my_tasks_path
      expect(response.body).to include("Ship it")
      get edit_task_path(task)
      expect(response).to have_http_status(:ok)

      patch task_path(task), params: { task: { title: "Ship it now", assignee_ids: [ "" ] } }
      expect(task.reload).to have_attributes(title: "Ship it now")
      expect(in_tenant(org) { task.assignees.to_a }).to be_empty

      expect { post duplicate_task_path(task) }.to change { Tenant.unscoped { Task.count } }.by(1)
      expect { delete task_path(task) }.to change { Tenant.unscoped { Task.count } }.by(-1)
    end

    it "shows validation errors" do
      post project_tasks_path(project), params: { task: { title: "" } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "ignores submitted organization, project and reporter" do
      other = create(:organization)
      sneaky = create(:user)
      post project_tasks_path(project), params: { task: { title: "Sneaky", organization_id: other.id, project_id: 0, reporter_id: sneaky.id } }
      expect(find_task("Sneaky")).to have_attributes(organization_id: org.id, project_id: project.id, reporter_id: admin.id)
    end

    it "does not assign people outside the project" do
      outsider = user_with("team_member", on_project: false)
      post project_tasks_path(project), params: { task: { title: "Assign", assignee_ids: [ outsider.id, admin.id ] } }
      expect(in_tenant(org) { find_task("Assign").assignees.to_a }).to eq([ admin ])
    end

    it "adds subtasks and keeps the project completion in sync" do
      parent = make_task
      post task_subtasks_path(parent), params: { task: { title: "Sub one" } }
      expect(find_task("Sub one").parent_id).to eq(parent.id)
      done = in_tenant(org) { TaskStatus.find_by!(name: "Done") }
      patch task_path(parent), params: { task: { task_status_id: done.id } }
      expect(parent.reload.completed_at).to be_present
      expect(project.reload.completion_percentage).to eq(50)
    end

    it "manages dependencies and refuses cycles" do
      a, b = make_task, make_task
      post task_dependencies_path(a), params: { task_dependency: { depends_on_key: "#{project.code}-#{b.number}" } }
      expect(in_tenant(org) { a.reload.blocked? }).to be(true)
      post task_dependencies_path(b), params: { task_dependency: { depends_on_key: "#{project.code}-#{a.number}" } }
      expect(flash[:alert]).to match(/circular/)
      dep = Tenant.unscoped { TaskDependency.first }
      delete dependency_path(dep)
      expect(Tenant.unscoped { TaskDependency.count }).to eq(0)
    end

    it "exports CSV in the background and neutralises formulas" do
      make_task(title: "=HYPERLINK(\"x\")")
      body = run_export("tasks", project_id: project.id)
      expect(response.media_type).to eq("text/csv")
      expect(body).to include("'=HYPERLINK")
    end

    it "watches and unwatches" do
      task = make_task
      delete task_watch_path(task)
      expect(in_tenant(org) { task.watching?(admin) }).to be(false)
      post task_watch_path(task)
      expect(in_tenant(org) { task.watching?(admin) }).to be(true)
    end

    it "records task activity in the audit log" do
      task = make_task
      patch task_path(task), params: { task: { priority: "critical" } }
      get activity_logs_path(type: "Task")
      expect(response.body).to include("priority")
    end
  end

  describe "comments" do
    before { sign_in admin }

    it "adds, edits and deletes a comment with turbo streams and mentions a member" do
      task = make_task
      dev = user_with("team_member")
      post task_comments_path(task), params: { comment: { body: "Looks good @#{dev.username}" } }, as: :turbo_stream
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      comment = Tenant.unscoped { Comment.last }
      expect(Tenant.unscoped { comment.mentioned_users.to_a }).to eq([ dev ])

      get task_path(task)
      expect(response.body).to include("Looks good", %(<span class="mention">@#{dev.username}</span>))

      patch comment_path(comment), params: { comment: { body: "Edited" } }, as: :turbo_stream
      expect(comment.reload).to have_attributes(body: "Edited")
      expect(comment.edited_at).to be_present

      post task_comments_path(task), params: { comment: { body: "A reply", parent_id: comment.id } }
      expect(Tenant.unscoped { Comment.last.parent_id }).to eq(comment.id)

      delete comment_path(comment), as: :turbo_stream
      expect(Tenant.unscoped { Comment.count }).to eq(0)
    end

    it "escapes HTML in comments" do
      task = make_task
      post task_comments_path(task), params: { comment: { body: "<script>alert(1)</script>" } }
      get task_path(task)
      expect(response.body).not_to include("<script>alert(1)</script>")
    end

    it "does not let members edit other people's comments" do
      task = make_task
      comment = in_tenant(org) { task.comments.create!(user: admin, body: "mine") }
      sign_out admin
      sign_in user_with("team_member")
      patch comment_path(comment), params: { comment: { body: "hijack" } }
      expect(response).to have_http_status(:forbidden)
      delete comment_path(comment)
      expect(response).to have_http_status(:forbidden)
      expect(comment.reload.body).to eq("mine")
    end
  end

  describe "attachments" do
    include ActiveJob::TestHelper

    before { sign_in admin }

    def upload!(task, *files) = perform_enqueued_jobs { post task_attachments_path(task), params: { task: { files: files } } }

    let(:text_file) { Rack::Test::UploadedFile.new(StringIO.new("hello"), "text/plain", original_filename: "notes.txt") }

    it "uploads, downloads through the app and removes a file" do
      task = make_task
      expect { post task_attachments_path(task), params: { task: { files: [ text_file ] } } }.to have_enqueued_job(AttachUploadJob)
      expect(task.reload.files.count).to eq(0)
      expect(flash[:notice]).to match(/processing in the background/)
      perform_enqueued_jobs
      expect(task.reload.files.count).to eq(1)

      attachment = task.files.first
      get attachment_path(attachment)
      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("hello")
      expect(response.headers["Content-Disposition"]).to start_with("attachment")

      delete attachment_path(attachment)
      expect(task.reload.files.count).to eq(0)
    end

    it "rejects executables, oversized and mislabelled files" do
      task = make_task
      exe = Rack::Test::UploadedFile.new(StringIO.new("MZ\x90\x00"), "application/x-msdownload", original_filename: "evil.exe")
      html = Rack::Test::UploadedFile.new(StringIO.new("<html><script>1</script></html>"), "text/plain", original_filename: "page.html")
      expect { post task_attachments_path(task), params: { task: { files: [ exe, html ] } } }.not_to have_enqueued_job(AttachUploadJob)
      expect(task.reload.files.count).to eq(0)
      expect(flash[:alert]).to match(/not an allowed file type/)
    end

    it "fails a renamed executable in the background, tells the uploader and lets them dismiss it" do
      task = make_task
      fake = Rack::Test::UploadedFile.new(StringIO.new("MZ\x90\x00\x03"), "image/png", original_filename: "photo.png")
      upload!(task, fake)
      expect(task.reload.files.count).to eq(0)
      upload = Tenant.unscoped { Upload.last }
      expect(upload).to be_failed
      expect(upload.error).to match(/not an allowed file type/)
      expect(Tenant.unscoped { Notification.where(kind: "upload_failed", recipient: admin).count }).to eq(1)

      get task_uploads_path(task)
      expect(response.body).to include("photo.png", "not an allowed file type")
      delete upload_path(upload)
      expect(Tenant.unscoped { Upload.exists?(upload.id) }).to be(false)
    end

    it "shows queued uploads to their owner only" do
      task = make_task
      post task_attachments_path(task), params: { task: { files: [ text_file ] } }
      get task_uploads_path(task)
      expect(response.body).to include("notes.txt", "Processing")
      other = user_with("team_member")
      sign_out admin
      sign_in other
      get task_uploads_path(task)
      expect(response.body).not_to include("notes.txt")
    end

    it "does not attach when the uploader lost permission before the job ran" do
      task = make_task
      member = user_with("team_member")
      sign_out admin
      sign_in member
      post task_attachments_path(task), params: { task: { files: [ text_file ] } }
      in_tenant(org) { Membership.find_by!(user: member).update!(role: Role.system("viewer")) }
      perform_enqueued_jobs
      expect(task.reload.files.count).to eq(0)
      expect(Tenant.unscoped { Upload.last }.error).to match(/permission/)
    end

    it "refuses downloads from another organization" do
      task = make_task
      upload!(task, text_file)
      attachment = task.reload.files.first

      other_org, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      get attachment_path(attachment)
      expect(response).to have_http_status(:not_found)
      delete attachment_path(attachment)
      expect(response).to have_http_status(:not_found)
      expect(task.reload.files.count).to eq(1)
      expect(other_org).to be_present
    end
  end

  describe "my tasks tabs" do
    before { sign_in admin }

    it "separates tasks assigned to me from tasks I created, with counts and the same filters" do
      other = user_with("team_member")
      mine_assigned = make_task(title: "Assigned to admin", reporter: other, assignees: [ admin ])
      mine_created = make_task(title: "Created by admin", reporter: admin, assignees: [ other ])
      both = make_task(title: "Both by admin", reporter: admin, assignees: [ admin ])
      neither = make_task(title: "Neither", reporter: other, assignees: [ other ])

      get my_tasks_path
      doc = Nokogiri::HTML(response.body)
      expect(doc.css(".nav-tabs .nav-link").map { |a| a.text.squish }).to eq([ "Assigned to me 2", "Created by me 2" ])
      expect(doc.at_css(".nav-tabs .nav-link.active").text).to include("Assigned to me")
      table = Nokogiri::HTML(response.body).css("table").text
      expect(table).to include(mine_assigned.title, both.title)
      expect(table).not_to include(mine_created.title)
      expect(table).not_to include(neither.title)

      get my_tasks_path(tab: "created")
      expect(Nokogiri::HTML(response.body).at_css(".nav-tabs .nav-link.active").text).to include("Created by me")
      expect(response.body).to include(mine_created.title, both.title)
      expect(Nokogiri::HTML(response.body).css("table").text).not_to include(mine_assigned.title)
      expect(response.body).to include('name="tab"')

      get my_tasks_path(tab: "created", q: "Both")
      expect(Nokogiri::HTML(response.body).css("table").text).to include(both.title)
      expect(Nokogiri::HTML(response.body).css("table").text).not_to include(mine_created.title)
      expect(neither).to be_present
    end

    it "falls back to the assigned tab for an unknown tab and offers 'all tasks' on both" do
      done = in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.find_by!(category: "done") }
      finished = make_task(title: "Finished by me", reporter: admin, task_status: done)
      get my_tasks_path(tab: "bogus")
      expect(Nokogiri::HTML(response.body).at_css(".nav-tabs .nav-link.active").text).to include("Assigned to me")
      get my_tasks_path(tab: "created")
      expect(response.body).not_to include(finished.title)
      get my_tasks_path(tab: "created", scope: "all")
      expect(response.body).to include(finished.title)
    end
  end

  describe "permissions" do
    it "lets a viewer read but not change anything" do
      task = make_task
      viewer = user_with("viewer")
      sign_in viewer
      get project_tasks_path(project)
      expect(response).to have_http_status(:ok)
      get task_path(task)
      expect(response).to have_http_status(:ok)
      get new_project_task_path(project)
      expect(response).to have_http_status(:forbidden)
      post project_tasks_path(project), params: { task: { title: "No" } }
      expect(response).to have_http_status(:forbidden)
      patch task_path(task), params: { task: { title: "No" } }
      expect(response).to have_http_status(:forbidden)
      delete task_path(task)
      expect(response).to have_http_status(:forbidden)
      post task_comments_path(task), params: { comment: { body: "hi" } }
      expect(response).to have_http_status(:forbidden)
    end

    it "lets a team member update only tasks they are assigned to, and not reassign" do
      mine = make_task(title: "Mine")
      theirs = make_task(title: "Theirs")
      dev = user_with("team_member")
      in_tenant(org) { mine.assignees << dev }
      sign_in dev

      patch task_path(mine), params: { task: { description: "progress", assignee_ids: [ admin.id ] } }
      expect(response).to redirect_to(task_path(mine))
      expect(mine.reload.description).to eq("progress")
      expect(in_tenant(org) { mine.assignees.to_a }).to eq([ dev ])

      patch task_path(theirs), params: { task: { description: "nope" } }
      expect(response).to have_http_status(:forbidden)
      post project_tasks_path(project), params: { task: { title: "Mine too" } }
      expect(response).to have_http_status(:forbidden)

      post task_comments_path(theirs), params: { comment: { body: "can comment" } }
      expect(Tenant.unscoped { Comment.count }).to eq(1)
    end

    it "treats a project-level viewer as read-only even with a write role" do
      task = make_task
      lead = user_with("team_lead", project_role: "viewer")
      sign_in lead
      patch task_path(task), params: { task: { title: "No" } }
      expect(response).to have_http_status(:forbidden)
    end

    it "makes tasks in archived projects read-only" do
      task = make_task
      in_tenant(org) { project.archive! }
      sign_in admin
      patch task_path(task), params: { task: { title: "No" } }
      expect(response).to have_http_status(:forbidden)
      get task_path(task)
      expect(response).to have_http_status(:ok)
    end

    it "hides tasks of private projects from non-members" do
      in_tenant(org) { project.update!(visibility: "private") }
      task = make_task
      outsider = user_with("team_member", on_project: false)
      sign_in outsider
      get task_path(task)
      expect(response).to have_http_status(:not_found)
      get project_tasks_path(project)
      expect(response).to have_http_status(:not_found)
      get my_tasks_path
      expect(response.body).not_to include(task.title)
    end
  end

  describe "tenant isolation" do
    it "returns 404 for every task route of another organization" do
      task = make_task
      comment = in_tenant(org) { task.comments.create!(user: admin, body: "secret") }
      _other_org, other_admin = create_org_with("org_admin")
      sign_in other_admin

      get task_path(task)
      expect(response).to have_http_status(:not_found)
      get edit_task_path(task)
      expect(response).to have_http_status(:not_found)
      patch task_path(task), params: { task: { title: "x" } }
      expect(response).to have_http_status(:not_found)
      delete task_path(task)
      expect(response).to have_http_status(:not_found)
      post duplicate_task_path(task)
      expect(response).to have_http_status(:not_found)
      get project_tasks_path(project)
      expect(response).to have_http_status(:not_found)
      post project_tasks_path(project), params: { task: { title: "x" } }
      expect(response).to have_http_status(:not_found)
      post task_comments_path(task), params: { comment: { body: "x" } }
      expect(response).to have_http_status(:not_found)
      patch comment_path(comment), params: { comment: { body: "x" } }
      expect(response).to have_http_status(:not_found)
      post task_dependencies_path(task), params: { task_dependency: { depends_on_key: "#{project.code}-#{task.number}" } }
      expect(response).to have_http_status(:not_found)
      post task_watch_path(task)
      expect(response).to have_http_status(:not_found)
      expect(task.reload.title).not_to eq("x")
    end

    it "cannot reference another organization's labels, categories or statuses" do
      foreign_label = nil
      other_org, _ = create_org_with("org_admin")
      foreign_label = in_tenant(other_org) { create(:label, organization: other_org) }
      sign_in admin
      post project_tasks_path(project), params: { task: { title: "Leak", label_ids: [ foreign_label.id ] } }
      expect(response).to have_http_status(:not_found)
      foreign_status = in_tenant(other_org) { TaskStatus.ensure_defaults!; TaskStatus.first }
      post project_tasks_path(project), params: { task: { title: "Leak2", task_status_id: foreign_status.id } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(Tenant.unscoped { Task.where(title: %w[Leak Leak2]).count }).to eq(0)
    end
  end

  describe "task settings" do
    it "lets a project manager manage statuses, categories and labels" do
      pm = user_with("project_manager", on_project: false)
      sign_in pm
      get task_options_path
      expect(response).to have_http_status(:ok)
      post task_option_kind_path("statuses"), params: { task_option: { name: "QA", category: "in_progress", color: "amber" } }
      post task_option_kind_path("categories"), params: { task_option: { name: "Backend", color: "indigo" } }
      post task_option_kind_path("labels"), params: { task_option: { name: "urgent", color: "rose" } }
      expect(in_tenant(org) { [ TaskStatus.exists?(name: "QA"), TaskCategory.exists?(name: "Backend"), Label.exists?(name: "urgent") ] }).to all(be(true))

      label = in_tenant(org) { Label.find_by!(name: "urgent") }
      patch update_task_option_path("labels", label), params: { task_option: { name: "blocker" } }
      expect(label.reload.name).to eq("blocker")
      delete destroy_task_option_path("labels", label)
      expect(in_tenant(org) { Label.exists?(label.id) }).to be(false)
    end

    it "refuses to delete a status that tasks use and rejects invalid colours" do
      make_task
      pm = user_with("project_manager", on_project: false)
      sign_in pm
      todo = in_tenant(org) { TaskStatus.find_by!(name: "To Do") }
      delete destroy_task_option_path("statuses", todo)
      expect(in_tenant(org) { TaskStatus.exists?(todo.id) }).to be(true)
      post task_option_kind_path("labels"), params: { task_option: { name: "bad", color: "javascript:alert(1)" } }
      expect(in_tenant(org) { Label.exists?(name: "bad") }).to be(false)
    end

    it "forbids members from changing settings but lets them look" do
      sign_in user_with("team_member")
      get task_options_path
      expect(response).to have_http_status(:ok)
      post task_option_kind_path("labels"), params: { task_option: { name: "x", color: "rose" } }
      expect(response).to have_http_status(:forbidden)
    end

    it "cannot touch another organization's options" do
      other_org, _ = create_org_with("org_admin")
      foreign = in_tenant(other_org) { create(:label, organization: other_org) }
      sign_in admin
      delete destroy_task_option_path("labels", foreign)
      expect(response).to have_http_status(:not_found)
    end
  end
end
