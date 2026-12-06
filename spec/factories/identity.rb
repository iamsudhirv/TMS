FactoryBot.define do
  factory :organization do
    sequence(:name) { |n| "Organization #{n}" }
    time_zone { "UTC" }
  end

  factory :user do
    sequence(:email) { |n| "user#{n}@example.test" }
    sequence(:username) { |n| "user#{n}" }
    first_name { "Test" }
    last_name { "User" }
    password { "password1234" }
    password_confirmation { "password1234" }
  end

  factory :membership do
    organization
    user
    role { Role.system("team_member") }
    status { "active" }
    joined_at { Time.current }
  end

  factory :invitation do
    organization
    association :invited_by, factory: :user
    role { Role.system("team_member") }
    sequence(:email) { |n| "invitee#{n}@example.test" }
  end
end

FactoryBot.define do
  factory :project do
    organization
    sequence(:name) { |n| "Project #{n}" }
    sequence(:code) { |n| "PRJ#{n}" }
    project_manager { association :user }

    # The manager must belong to the organization before the project is valid.
    before(:create) do |project|
      Tenant.with(project.organization) do
        Membership.find_or_create_by!(organization: project.organization, user: project.project_manager) do |m|
          m.role = Role.system("project_manager")
        end
      end
    end
  end
end

FactoryBot.define do
  factory :task do
    organization
    project { association :project, organization: organization }
    reporter { project.project_manager }
    sequence(:title) { |n| "Task #{n}" }

    before(:create) do |task|
      Tenant.with(task.organization) { TaskStatus.ensure_defaults! }
    end
  end

  factory :label do
    organization
    sequence(:name) { |n| "label-#{n}" }
  end
end
