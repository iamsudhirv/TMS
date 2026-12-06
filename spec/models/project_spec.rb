require "rails_helper"

RSpec.describe Project do
  let!(:org) { create(:organization) }
  let(:manager) { create(:user) }

  def build_project(**attrs)
    Tenant.with(org) do
      Membership.find_or_create_by!(organization: org, user: manager) { |m| m.role = Role.system("project_manager") }
      Project.new({ organization: org, name: "Website", code: "web", project_manager: manager }.merge(attrs))
    end
  end

  it "upcases codes and requires a valid format" do
    Tenant.with(org) do
      p = build_project(code: "web1"); expect(p).to be_valid; expect(p.code).to eq("WEB1")
      expect(build_project(code: "1ab")).not_to be_valid
    end
  end

  it "keeps codes unique within an organization but not across organizations" do
    Tenant.with(org) { build_project.save! }
    Tenant.with(org) { expect(build_project).not_to be_valid }
    other = create(:organization)
    Tenant.with(other) do
      Membership.create!(organization: other, user: manager, role: Role.system("project_manager"))
      expect(Project.new(organization: other, name: "Web", code: "WEB", project_manager: manager)).to be_valid
    end
  end

  it "rejects due dates before start dates, bad completion and negative budget" do
    Tenant.with(org) do
      expect(build_project(start_date: Date.today, due_date: Date.yesterday)).not_to be_valid
      expect(build_project(completion_percentage: 101)).not_to be_valid
      expect(build_project(budget: -1)).not_to be_valid
    end
  end

  it "requires the manager to be an active member of the organization" do
    Tenant.with(org) { expect(build_project(project_manager: create(:user))).not_to be_valid }
  end

  it "adds the manager as a project member and follows manager changes" do
    Tenant.with(org) do
      project = build_project.tap(&:save!)
      expect(project.role_of(manager)).to eq("manager")
      other = create(:user)
      create(:membership, organization: org, user: other)
      project.update!(project_manager: other)
      expect(project.role_of(other)).to eq("manager")
    end
  end

  it "syncs tags and categories" do
    Tenant.with(org) do
      project = build_project(tag_list: "Web, urgent, web", category_name: "Client work").tap(&:save!)
      expect(project.project_tags.pluck(:name)).to contain_exactly("web", "urgent")
      project.update!(tag_list: "urgent")
      expect(project.reload.project_tags.pluck(:name)).to eq([ "urgent" ])
      expect(project.project_category.name).to eq("Client work")
    end
  end

  it "archives and restores" do
    Tenant.with(org) do
      project = build_project.tap(&:save!)
      project.archive!
      expect(project).to be_archived
      project.unarchive!
      expect(project.status).to eq("active")
    end
  end

  it "does not allow removing the project manager's membership" do
    Tenant.with(org) do
      project = build_project.tap(&:save!)
      expect(project.project_memberships.find_by(user: manager).destroy).to be false
    end
  end

  it "is audited" do
    Tenant.with(org) do
      expect { build_project.save! }.to change { ActivityLog.where(trackable_type: "Project", action: "created").count }.by(1)
    end
  end
end

RSpec.describe Projects::Stats do
  it "counts projects by status from the database" do
    org = create(:organization)
    Tenant.with(org) do
      create(:project, organization: org, status: "active")
      create(:project, organization: org, status: "active", due_date: 2.days.ago, completion_percentage: 40)
      create(:project, organization: org, status: "completed")
      create(:project, organization: org, status: "on_hold")
      stats = described_class.for_projects(Project.all)
      expect(stats).to include(total: 4, active: 2, completed: 1, on_hold: 1, overdue: 1)
    end
  end
end
