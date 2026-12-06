require "rails_helper"

RSpec.describe "New task form: reporter and multi-selects", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user, first_name: "Ada", last_name: "Admin") }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin, code: "ABC") } }

  def member(role, name, on_project: true)
    u = create(:user, first_name: name, last_name: "Person")
    in_tenant(org) do
      create(:membership, organization: org, user: u, role: Role.system(role))
      project.project_memberships.create!(user: u) if on_project
    end
    u
  end

  def created(title) = Tenant.unscoped { Task.find_by!(title: title) }

  before { sign_in admin }

  it "shows a reporter select (defaulting to you) and JavaScript multi-selects for assignees and labels" do
    dev = member("team_member", "Dina")
    in_tenant(org) { create(:label, organization: org, name: "backend", color: "sky") }
    get new_project_task_path(project)
    doc = Nokogiri::HTML(response.body)
    reporter = doc.at_css("select#task_reporter_id")
    expect(reporter.css("option[selected]").map(&:text)).to eq([ "Ada Admin" ])
    expect(reporter.css("option").map(&:text)).to include("Ada Admin", "Dina Person")
    assignees = doc.at_css("select#task_assignee_ids")
    expect(assignees["multiple"]).not_to be_nil
    expect(assignees["data-controller"]).to eq("multiselect")
    expect(assignees.at_css("option[value='#{dev.id}']")["data-initials"]).to eq("DP")
    expect(assignees["size"]).to be_nil
    labels = doc.at_css("select#task_label_ids")
    expect(labels["data-controller"]).to eq("multiselect")
    expect(labels.at_css("option[data-color=sky]").text).to eq("backend")
    expect(response.body).not_to include("Hold Ctrl/Cmd")
  end

  it "puts details & people in the right-hand sidebar next to the title and description" do
    get new_project_task_path(project)
    doc = Nokogiri::HTML(response.body)
    main = doc.at_css(".task-form-layout > .col-lg-8")
    side = doc.at_css(".task-form-layout > aside.col-lg-4 .form-side")
    expect(main.at_css("input#task_title")).to be_present
    expect(main.at_css("textarea#task_description")).to be_present
    expect(main.at_css("input[type=submit]")).to be_present
    expect(main.at_css("select")).to be_nil
    %w[task_task_status_id task_priority task_task_type task_task_category_id task_reporter_id task_assignee_ids task_label_ids task_start_date task_due_date task_hours_required parent_key].each do |id|
      expect(side.at_css("##{id}")).to be_present, "expected ##{id} in the sidebar"
    end
    expect(side.at_css("h2").text).to include("Details & people")
  end

  it "creates a task with several assignees, labels and the chosen reporter" do
    dev1 = member("team_member", "Dina")
    dev2 = member("team_member", "Dev")
    pm = member("project_manager", "Pia")
    l1, l2 = in_tenant(org) { [ create(:label, organization: org), create(:label, organization: org) ] }
    post project_tasks_path(project), params: { task: { title: "Multi", reporter_id: pm.id, assignee_ids: [ "", dev1.id, dev2.id ], label_ids: [ "", l1.id, l2.id ] } }
    task = created("Multi")
    expect(task.reporter_id).to eq(pm.id)
    expect(in_tenant(org) { [ task.assignees.map(&:id).sort, task.labels.map(&:id).sort ] }).to eq([ [ dev1.id, dev2.id ].sort, [ l1.id, l2.id ].sort ])
  end

  it "defaults the reporter to the signed-in user and ignores people outside the project" do
    outsider = member("team_member", "Olga", on_project: false)
    post project_tasks_path(project), params: { task: { title: "Default reporter" } }
    expect(created("Default reporter").reporter_id).to eq(admin.id)
    post project_tasks_path(project), params: { task: { title: "Sneaky reporter", reporter_id: outsider.id } }
    expect(created("Sneaky reporter").reporter_id).to eq(admin.id)
    _o, foreign = create_org_with("org_admin")
    post project_tasks_path(project), params: { task: { title: "Foreign reporter", reporter_id: foreign.id } }
    expect(created("Foreign reporter").reporter_id).to eq(admin.id)
  end

  it "lets people who can assign change the reporter later, from project members only" do
    pm = member("project_manager", "Pia")
    task = in_tenant(org) { create(:task, organization: org, project: project) }
    patch task_path(task), params: { task: { reporter_id: pm.id } }
    expect(in_tenant(org) { task.reload.reporter_id }).to eq(pm.id)
    outsider = member("team_member", "Olga", on_project: false)
    patch task_path(task), params: { task: { reporter_id: outsider.id } }
    expect(in_tenant(org) { task.reload.reporter_id }).to eq(pm.id)
    get edit_task_path(task)
    expect(Nokogiri::HTML(response.body).css("select#task_reporter_id option[selected]").map(&:text)).to eq([ "Pia Person" ])
  end

  it "shows a plain reporter (no select) to people who cannot assign, and keeps them as the reporter" do
    qa = member("qa", "Quinn")
    sign_out admin
    sign_in qa
    get new_project_task_path(project)
    doc = Nokogiri::HTML(response.body)
    expect(doc.at_css("select#task_reporter_id")).to be_nil
    expect(doc.at_css("select#task_assignee_ids")).to be_nil
    expect(doc.text).to include("Quinn Person", "(you)")
    post project_tasks_path(project), params: { task: { title: "By QA", reporter_id: admin.id } }
    expect(created("By QA").reporter_id).to eq(qa.id)
  end
end
