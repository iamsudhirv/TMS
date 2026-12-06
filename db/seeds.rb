# Permissions and system roles are required in every environment.
Rbac::Seeder.call
puts "Seeded #{Permission.count} permissions and #{Role.where(organization_id: nil).count} system roles."

# Demo data is for development only.
if Rails.env.development?
  password = "password1234"
  unless Organization.exists?(slug: "acme")
    result = Organizations::Register.call(
      organization_params: { name: "Acme Inc", slug: "acme", industry: "Software", time_zone: "UTC" },
      user_params: { first_name: "Ada", last_name: "Admin", username: "ada", email: "admin@acme.test",
                     password: password, password_confirmation: password }
    )
    raise result.organization.errors.full_messages.to_sentence unless result.success?

    org = result.organization
    Tenant.with(org) do
      { "pm@acme.test" => [ "Pia", "Manager", "pia", "project_manager" ], "dev@acme.test" => [ "Dev", "Eloper", "dev", "team_member" ],
        "qa@acme.test" => [ "Quinn", "Tester", "quinn", "qa" ], "viewer@acme.test" => [ "Vic", "Viewer", "vic", "viewer" ] }.each do |email, (first, last, username, role)|
        user = User.create!(email: email, first_name: first, last_name: last, username: username, password: password, password_confirmation: password)
        Membership.create!(organization: org, user: user, role: Role.system(role), joined_at: Time.current)
      end
    end
    puts "Created demo org 'Acme Inc'. Sign in as admin@acme.test / #{password}"
  end

  User.find_or_create_by!(email: "root@tasku.test") do |u|
    u.assign_attributes(first_name: "Root", last_name: "Admin", username: "root", super_admin: true, password: password, password_confirmation: password)
  end
end
