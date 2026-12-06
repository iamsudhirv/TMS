require "rails_helper"

RSpec.describe Reports::Performance do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let(:from) { Date.current - 29 }
  let(:to) { Date.current }
  let(:done_status) { in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.completed } }
  let(:todo) { in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.default } }
  let(:hold) { in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.find_by!(name: "Blocked") } }
  let(:doing) { in_tenant(org) { TaskStatus.ensure_defaults!; TaskStatus.find_by!(name: "In Progress") } }

  def member(name)
    user = create(:user, first_name: name)
    in_tenant(org) do
      create(:membership, organization: org, user: user, role: Role.system("team_member"))
      project.project_memberships.create!(user: user)
    end
    user
  end

  def ticket(user, status: todo, due: nil, completed: nil)
    in_tenant(org) do
      t = create(:task, organization: org, project: project, task_status: status, assignees: [ user ], due_date: due)
      t.update_columns(completed_at: completed) if completed
      t
    end
  end

  def perf(members)
    in_tenant(org) { described_class.call(tasks: Task.where(project_id: project.id), entries: TimeEntry.where(project_id: project.id), from: from, to: to, members: members) }
  end

  it "counts done, in progress, pending, on hold and overdue per member" do
    dev = member("Dina")
    3.times { ticket(dev, status: done_status, due: 2.days.ago.to_date, completed: 5.days.ago) }
    ticket(dev, status: todo)
    ticket(dev, status: hold)
    ticket(dev, status: doing, due: 3.days.ago.to_date)
    row = perf([ dev ])[:members].first
    expect(row).to have_attributes(assigned: 6, done: 3, pending: 1, on_hold: 1, in_progress: 1, overdue: 1, finish_rate: 50, on_time_rate: 100)
  end

  it "rates a reliable finisher highly and recommends promotion with an increment" do
    star = member("Star")
    6.times { ticket(star, status: done_status, due: 2.days.ago.to_date, completed: 5.days.ago) }
    row = perf([ star ])[:members].first
    expect(row.score).to be >= 85
    expect(row).to have_attributes(verdict: "promote", rated?: true)
    expect(row.band.stars).to eq(5)
    expect(row.increment).to be_between(14, 20)
    expect(row.strengths).not_to be_empty
  end

  it "flags a member who misses deadlines and leaves work open as below expectations with no increment" do
    slow = member("Slow")
    ticket(slow, status: done_status, due: 20.days.ago.to_date, completed: 2.days.ago)
    4.times { ticket(slow, status: todo, due: 10.days.ago.to_date) }
    row = perf([ slow ])[:members].first
    expect(row.score).to be < 55
    expect(row.verdict).to be_in(%w[improve risk])
    expect(row.increment).to eq(0)
    expect(row.concerns.join).to include("past due")
  end

  it "does not rate people with too few tickets, and still lists them" do
    new_hire = member("Newbie")
    idle = member("Idle")
    ticket(new_hire, status: done_status, completed: 1.day.ago)
    rows = perf([ new_hire, idle ])[:members]
    expect(rows.map { |r| r.user.first_name }).to contain_exactly("Newbie", "Idle")
    expect(rows).to all(have_attributes(rated?: false, verdict: "unrated"))
  end

  it "lowers quality and caps the increment when tickets keep coming back" do
    sloppy = member("Sloppy")
    tickets = Array.new(6) { ticket(sloppy, status: done_status, due: 2.days.ago.to_date, completed: 5.days.ago) }
    in_tenant(org) { tickets.first(3).each { |t| ActivityLog.create!(organization: org, trackable: t, action: "qa_sent_back", user: admin) } }
    row = perf([ sloppy ])[:members].first
    expect(row.reworked).to eq(3)
    expect(row.increment).to be <= 5
    expect(row.concerns.join).to include("sent back")
  end
end
