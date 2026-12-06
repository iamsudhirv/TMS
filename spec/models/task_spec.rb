require "rails_helper"

RSpec.describe Task do
  let!(:org) { create(:organization) }
  let(:project) { in_tenant(org) { create(:project, organization: org) } }

  def make(attrs = {}) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

  def status(name) = in_tenant(org) { TaskStatus.find_by!(name: name) }

  it "numbers tasks per project and builds a key" do
    a, b = make, make
    expect([ a.number, b.number ]).to eq([ 1, 2 ])
    expect(a.key).to eq("#{project.code}-1")
    other = in_tenant(org) { create(:project, organization: org) }
    expect(make(project: other, reporter: other.project_manager).number).to eq(1)
  end

  it "starts in the first status and stamps completion" do
    task = make
    expect(task.task_status.name).to eq("To Do")
    in_tenant(org) { task.update!(task_status: status("Done")) }
    expect(task.reload.completed_at).to be_present
    in_tenant(org) { task.update!(task_status: status("To Do")) }
    expect(task.reload.completed_at).to be_nil
  end

  it "creates the reporter as a watcher" do
    task = make
    expect(in_tenant(org) { task.watching?(task.reporter) }).to be(true)
  end

  describe "validation" do
    it "requires a title and rejects bad enums and dates" do
      task = in_tenant(org) { build(:task, organization: org, project: project, title: "", priority: "x", task_type: "y", start_date: Date.today, due_date: Date.yesterday) }
      in_tenant(org) { expect(task).not_to be_valid }
      expect(task.errors.attribute_names).to include(:title, :priority, :task_type, :due_date)
    end

    it "rejects a status from another organization" do
      other = create(:organization)
      foreign = in_tenant(other) { TaskStatus.ensure_defaults!; TaskStatus.first }
      task = in_tenant(org) { build(:task, organization: org, project: project, task_status_id: foreign.id) }
      in_tenant(org) { expect(task).not_to be_valid }
    end

    it "limits nesting depth and forbids cycles" do
      a = make
      b = make(parent: a)
      c = make(parent: b)
      in_tenant(org) do
        expect(build(:task, organization: org, project: project, parent: c)).not_to be_valid
        a.parent = c
        expect(a).not_to be_valid
        expect(a.errors[:parent].to_sentence).to match(/own subtasks/)
      end
    end

    it "requires the parent to be in the same project" do
      other = in_tenant(org) { create(:project, organization: org) }
      foreign_parent = make(project: other, reporter: other.project_manager)
      in_tenant(org) { expect(build(:task, organization: org, project: project, parent: foreign_parent)).not_to be_valid }
    end
  end

  describe "dependencies" do
    let!(:a) { make }
    let!(:b) { make }
    let!(:c) { make }

    it "blocks completion until blockers are done" do
      in_tenant(org) { TaskDependency.create!(task: a, depends_on: b) }
      in_tenant(org) do
        expect(a.blocked?).to be(true)
        expect(a.update(task_status: status("Done"))).to be(false)
        b.update!(task_status: status("Done"))
        expect(a.reload.blocked?).to be(false)
        expect(a.update(task_status: status("Done"))).to be(true)
      end
    end

    it "prevents self, duplicate and circular dependencies" do
      in_tenant(org) do
        expect(TaskDependency.new(task: a, depends_on: a)).not_to be_valid
        TaskDependency.create!(task: a, depends_on: b)
        TaskDependency.create!(task: b, depends_on: c)
        expect(TaskDependency.new(task: a, depends_on: b)).not_to be_valid
        loop_link = TaskDependency.new(task: c, depends_on: a)
        expect(loop_link).not_to be_valid
        expect(loop_link.errors[:depends_on].to_sentence).to match(/circular/)
      end
    end

    it "rejects dependencies across projects" do
      other = in_tenant(org) { create(:project, organization: org) }
      foreign = make(project: other, reporter: other.project_manager)
      in_tenant(org) { expect(TaskDependency.new(task: a, depends_on: foreign)).not_to be_valid }
    end
  end

  describe "progress" do
    it "averages subtasks and rolls up to the project" do
      parent = make
      kids = Array.new(2) { make(parent: parent) }
      in_tenant(org) { kids.first.update!(task_status: status("Done")) }
      expect(in_tenant(org) { parent.progress }).to eq(50)
      expect(project.reload.completion_percentage).to eq(33) # 1 of 3 tasks done
    end
  end

  describe "assignees" do
    it "must be project members" do
      task = make
      outsider = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: outsider) }
      in_tenant(org) { expect(TaskAssignee.new(task: task, user: outsider)).not_to be_valid }
      member = project.project_manager
      in_tenant(org) { expect(TaskAssignee.new(task: task, user: member)).to be_valid }
    end
  end

  describe "tenant isolation" do
    it "never returns tasks from another organization" do
      task = make
      other = create(:organization)
      in_tenant(other) { expect(Task.find_by(id: task.id)).to be_nil }
      expect(Task.count).to eq(0) # no tenant context fails closed
    end
  end

  describe Comment do
    it "resolves @mentions of project members and adds them as watchers" do
      task = make
      dev = create(:user, username: "devon")
      outsider = create(:user, username: "outsider")
      in_tenant(org) do
        create(:membership, organization: org, user: dev)
        create(:membership, organization: org, user: outsider)
        project.project_memberships.create!(user: dev)
        comment = task.comments.create!(user: task.reporter, body: "Hi @devon and @outsider and @nobody")
        expect(comment.mentioned_users).to contain_exactly(dev)
        expect(task.watching?(dev)).to be(true)
        expect(task.watching?(outsider)).to be(false)
      end
    end

    it "allows only one level of replies on the same task" do
      task = make
      other_task = make
      in_tenant(org) do
        root = task.comments.create!(user: task.reporter, body: "root")
        reply = task.comments.create!(user: task.reporter, body: "reply", parent: root)
        expect(task.comments.build(user: task.reporter, body: "x", parent: reply)).not_to be_valid
        expect(other_task.comments.build(user: task.reporter, body: "x", parent: root)).not_to be_valid
      end
    end
  end
end
