require "rails_helper"

RSpec.describe "My tasks: bulk assign", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "ABC") } }
  let!(:person) { create(:user) }
  let!(:person_membership) { in_tenant(org) { create(:membership, organization: org, user: person, role: Role.system("team_member")) } }
  let!(:tasks) { in_tenant(org) { Array.new(3) { |i| create(:task, organization: org, project: project, reporter: admin, title: "Issue #{i}") } } }

  before { sign_in admin }

  def assignees_of(task) = in_tenant(org) { task.reload.assignee_ids }

  it "shows a checkbox per task and the bulk bar on the Created by me tab" do
    get my_tasks_path(tab: "created")
    html = Nokogiri::HTML(response.body)
    expect(html.css("input[name='task_ids[]']").size).to eq(3)
    expect(html.css("form#bulk-assign-form select[name=user_id]")).not_to be_empty
  end

  it "skips people who are not project members unless 'add to project' is ticked" do
    post bulk_assign_tasks_path, params: { task_ids: tasks.map(&:id), user_id: person.id, tab: "created" }
    expect(response).to redirect_to(my_tasks_path)
    expect(flash[:alert]).to include("3 skipped because")
    expect(tasks.map { |t| assignees_of(t) }).to all(be_empty)
  end

  it "assigns every selected task and adds the person to the project when asked" do
    post bulk_assign_tasks_path, params: { task_ids: tasks.first(2).map(&:id), user_id: person.id, add_to_project: "1" }
    expect(flash[:notice]).to eq("2 tasks assigned to #{person.full_name}.")
    expect(tasks.first(2).map { |t| assignees_of(t) }).to all(eq([ person.id ]))
    expect(assignees_of(tasks.last)).to be_empty
    expect(in_tenant(org) { project.project_memberships.exists?(user_id: person.id) }).to be(true)
  end

  it "does not double-assign and reports what was already assigned" do
    in_tenant(org) { project.project_memberships.create!(user: person); tasks.first.assignees << person }
    post bulk_assign_tasks_path, params: { task_ids: tasks.map(&:id), user_id: person.id }
    expect(flash[:notice]).to eq("2 tasks assigned to #{person.full_name}.")
    expect(flash[:alert]).to include("1 already assigned")
    expect(assignees_of(tasks.first)).to eq([ person.id ])
  end

  it "ignores people outside the organization and tasks the user cannot see" do
    outsider = create(:user)
    post bulk_assign_tasks_path, params: { task_ids: tasks.map(&:id), user_id: outsider.id }
    expect(flash[:alert]).to eq("Choose a person to assign to.")
    expect(tasks.map { |t| assignees_of(t) }).to all(be_empty)
  end

  it "refuses people who may not assign work" do
    viewer = create(:user)
    in_tenant(org) { create(:membership, organization: org, user: viewer, role: Role.system("viewer")); project.project_memberships.create!(user: viewer) }
    sign_out admin
    sign_in viewer
    post bulk_assign_tasks_path, params: { task_ids: tasks.map(&:id), user_id: person.id, add_to_project: "1" }
    expect(tasks.map { |t| assignees_of(t) }).to all(be_empty)
  end
end
