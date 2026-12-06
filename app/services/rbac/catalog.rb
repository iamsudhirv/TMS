module Rbac
  # Single source of truth for permission keys and the default system roles.
  module Catalog
    PERMISSIONS = {
      "organization" => { "organization.manage" => "Edit organization profile",
                          "organization.settings" => "Configure organization settings",
                          "organization.delete" => "Suspend or delete the organization" },
      "users"        => { "users.view" => "View organization members",
                          "users.manage" => "Invite, deactivate and change roles of members" },
      "roles"        => { "roles.manage" => "Create and edit custom roles and permissions" },
      "projects"     => { "projects.view" => "View projects they belong to",
                          "projects.view_all" => "View every project in the organization",
                          "projects.create" => "Create projects",
                          "projects.update" => "Edit projects",
                          "projects.delete" => "Delete or archive projects",
                          "projects.manage_members" => "Manage project members" },
      "tasks"        => { "tasks.view" => "View tasks",
                          "tasks.create" => "Create tasks",
                          "tasks.update" => "Edit any task",
                          "tasks.update_own" => "Update assigned tasks",
                          "tasks.delete" => "Delete tasks",
                          "tasks.assign" => "Assign tasks",
                          "tasks.review" => "Review, approve or reject work",
                          "tasks.configure" => "Configure statuses, categories and labels" },
      "collaboration" => { "comments.create" => "Comment on tasks",
                           "attachments.create" => "Upload attachments" },
      "time"         => { "time.track" => "Track working time",
                          "time.view_all" => "View everyone's timesheets" },
      "reports"      => { "reports.view" => "View reports and analytics" },
      "audit"        => { "audit.view" => "View the organization audit log" }
    }.freeze

    ALL = PERMISSIONS.values.flat_map(&:keys).freeze

    VIEW = %w[projects.view tasks.view users.view].freeze
    MEMBER = VIEW + %w[tasks.update_own comments.create attachments.create time.track].freeze
    LEAD = MEMBER + %w[tasks.create tasks.update tasks.assign tasks.review reports.view].freeze

    ROLES = [
      { key: "super_admin", name: "Super Admin", rank: 0, description: "Platform administrator with unrestricted access.", permissions: ALL },
      { key: "org_admin", name: "Organization Admin", rank: 10, description: "Full control of the organization.", permissions: ALL },
      { key: "project_manager", name: "Project Manager", rank: 20, description: "Runs projects, deadlines and teams.",
        permissions: LEAD + %w[projects.view_all projects.create projects.update projects.manage_members tasks.delete tasks.configure time.view_all] },
      { key: "team_lead", name: "Team Lead", rank: 30, description: "Creates, assigns and reviews team work.", permissions: LEAD },
      { key: "team_member", name: "Developer / Team Member", rank: 40, description: "Works on assigned tasks.", permissions: MEMBER },
      { key: "qa", name: "QA / Tester", rank: 50, description: "Tests work and reports bugs.", permissions: MEMBER + %w[tasks.create tasks.review] },
      { key: "viewer", name: "Viewer", rank: 60, description: "Read-only access.", permissions: VIEW }
    ].freeze
  end
end
