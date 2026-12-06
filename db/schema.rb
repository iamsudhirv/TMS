# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_03_000200) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "activity_logs", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "user_id"
    t.string "trackable_type", null: false
    t.bigint "trackable_id", null: false
    t.string "action", null: false
    t.jsonb "previous_values", default: {}, null: false
    t.jsonb "new_values", default: {}, null: false
    t.string "ip_address"
    t.datetime "created_at", null: false
    t.index ["organization_id", "created_at"], name: "index_activity_logs_on_organization_id_and_created_at"
    t.index ["organization_id"], name: "index_activity_logs_on_organization_id"
    t.index ["trackable_type", "trackable_id", "created_at"], name: "index_activity_logs_on_trackable"
    t.index ["user_id"], name: "index_activity_logs_on_user_id"
  end

  create_table "comment_mentions", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "comment_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["comment_id", "user_id"], name: "index_comment_mentions_on_comment_id_and_user_id", unique: true
    t.index ["comment_id"], name: "index_comment_mentions_on_comment_id"
    t.index ["organization_id"], name: "index_comment_mentions_on_organization_id"
    t.index ["user_id"], name: "index_comment_mentions_on_user_id"
  end

  create_table "comments", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "task_id", null: false
    t.bigint "user_id", null: false
    t.bigint "parent_id"
    t.text "body", null: false
    t.datetime "edited_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["body"], name: "index_comments_on_body_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["organization_id"], name: "index_comments_on_organization_id"
    t.index ["parent_id"], name: "index_comments_on_parent_id"
    t.index ["task_id", "created_at"], name: "index_comments_on_task_id_and_created_at"
    t.index ["task_id"], name: "index_comments_on_task_id"
    t.index ["user_id"], name: "index_comments_on_user_id"
  end

  create_table "custom_fonts", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "created_by_id"
    t.string "name", null: false
    t.string "key", null: false
    t.string "google_family", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_custom_fonts_on_created_by_id"
    t.index ["organization_id", "key"], name: "index_custom_fonts_on_organization_id_and_key", unique: true
    t.index ["organization_id"], name: "index_custom_fonts_on_organization_id"
  end

  create_table "epics", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "project_id", null: false
    t.bigint "created_by_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "color", default: "indigo", null: false
    t.string "status", default: "open", null: false
    t.date "start_date"
    t.date "due_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_epics_on_created_by_id"
    t.index ["organization_id"], name: "index_epics_on_organization_id"
    t.index ["project_id", "name"], name: "index_epics_on_project_id_and_name", unique: true
    t.index ["project_id"], name: "index_epics_on_project_id"
    t.check_constraint "due_date IS NULL OR start_date IS NULL OR due_date >= start_date", name: "epics_dates_order"
  end

  create_table "exports", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "user_id", null: false
    t.string "kind", null: false
    t.string "status", default: "queued", null: false
    t.jsonb "params", default: {}, null: false
    t.string "filename"
    t.integer "row_count"
    t.text "error"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_exports_on_expires_at"
    t.index ["organization_id", "user_id", "created_at"], name: "index_exports_on_organization_id_and_user_id_and_created_at"
    t.index ["organization_id"], name: "index_exports_on_organization_id"
    t.index ["user_id"], name: "index_exports_on_user_id"
  end

  create_table "invitations", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "role_id", null: false
    t.bigint "invited_by_id", null: false
    t.string "email", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "accepted_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "organization_id, lower((email)::text)", name: "index_invitations_on_org_and_lower_email"
    t.index ["invited_by_id"], name: "index_invitations_on_invited_by_id"
    t.index ["organization_id"], name: "index_invitations_on_organization_id"
    t.index ["role_id"], name: "index_invitations_on_role_id"
    t.index ["token_digest"], name: "index_invitations_on_token_digest", unique: true
  end

  create_table "labels", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.string "color", default: "sky", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "name"], name: "index_labels_on_organization_id_and_name", unique: true
    t.index ["organization_id"], name: "index_labels_on_organization_id"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "user_id", null: false
    t.bigint "role_id", null: false
    t.string "status", default: "active", null: false
    t.datetime "joined_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "status"], name: "index_memberships_on_organization_id_and_status"
    t.index ["organization_id", "user_id"], name: "index_memberships_on_organization_id_and_user_id", unique: true
    t.index ["organization_id"], name: "index_memberships_on_organization_id"
    t.index ["role_id"], name: "index_memberships_on_role_id"
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "recipient_id", null: false
    t.bigint "actor_id"
    t.bigint "task_id"
    t.string "kind", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "read_at"
    t.datetime "emailed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_notifications_on_actor_id"
    t.index ["organization_id"], name: "index_notifications_on_organization_id"
    t.index ["recipient_id", "created_at"], name: "index_notifications_on_recipient_id_and_created_at"
    t.index ["recipient_id", "read_at"], name: "index_notifications_on_recipient_id_and_read_at"
    t.index ["recipient_id"], name: "index_notifications_on_recipient_id"
    t.index ["task_id", "recipient_id", "kind", "created_at"], name: "index_notifications_for_reminder_dedupe"
    t.index ["task_id"], name: "index_notifications_on_task_id"
  end

  create_table "organizations", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.text "description"
    t.string "industry"
    t.string "contact_email"
    t.string "contact_phone"
    t.string "website"
    t.string "address"
    t.string "time_zone", default: "UTC", null: false
    t.string "date_format", default: "%d %b %Y", null: false
    t.integer "working_days", default: [1, 2, 3, 4, 5], null: false, array: true
    t.time "working_hours_start", default: "2000-01-01 09:00:00", null: false
    t.time "working_hours_end", default: "2000-01-01 17:00:00", null: false
    t.jsonb "settings", default: {}, null: false
    t.string "status", default: "active", null: false
    t.datetime "suspended_at"
    t.datetime "discarded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_organizations_on_slug", unique: true
    t.index ["status"], name: "index_organizations_on_status"
  end

  create_table "permissions", force: :cascade do |t|
    t.string "key", null: false
    t.string "resource", null: false
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_permissions_on_key", unique: true
  end

  create_table "project_categories", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "name"], name: "index_project_categories_on_organization_id_and_name", unique: true
    t.index ["organization_id"], name: "index_project_categories_on_organization_id"
  end

  create_table "project_memberships", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "project_id", null: false
    t.bigint "user_id", null: false
    t.string "project_role", default: "member", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_project_memberships_on_organization_id"
    t.index ["project_id", "user_id"], name: "index_project_memberships_on_project_id_and_user_id", unique: true
    t.index ["project_id"], name: "index_project_memberships_on_project_id"
    t.index ["user_id"], name: "index_project_memberships_on_user_id"
  end

  create_table "project_tags", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "project_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_project_tags_on_organization_id"
    t.index ["project_id", "name"], name: "index_project_tags_on_project_id_and_name", unique: true
    t.index ["project_id"], name: "index_project_tags_on_project_id"
  end

  create_table "projects", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "project_manager_id", null: false
    t.bigint "project_category_id"
    t.string "name", null: false
    t.string "code", null: false
    t.text "description"
    t.date "start_date"
    t.date "due_date"
    t.string "priority", default: "medium", null: false
    t.string "status", default: "planning", null: false
    t.string "visibility", default: "organization", null: false
    t.decimal "budget", precision: 14, scale: 2
    t.decimal "estimated_hours", precision: 10, scale: 2
    t.string "department"
    t.integer "completion_percentage", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "task_sequence", default: 0, null: false
    t.index ["name"], name: "index_projects_on_name_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["organization_id", "code"], name: "index_projects_on_organization_id_and_code", unique: true
    t.index ["organization_id", "due_date"], name: "index_projects_on_organization_id_and_due_date"
    t.index ["organization_id", "status"], name: "index_projects_on_organization_id_and_status"
    t.index ["organization_id"], name: "index_projects_on_organization_id"
    t.index ["project_category_id"], name: "index_projects_on_project_category_id"
    t.index ["project_manager_id"], name: "index_projects_on_project_manager_id"
    t.check_constraint "completion_percentage >= 0 AND completion_percentage <= 100", name: "projects_completion_range"
    t.check_constraint "due_date IS NULL OR start_date IS NULL OR due_date >= start_date", name: "projects_dates_order"
  end

  create_table "pull_requests", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "task_id", null: false
    t.bigint "added_by_id", null: false
    t.string "url", limit: 2048, null: false
    t.string "title", limit: 200
    t.string "provider", default: "other", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["added_by_id"], name: "index_pull_requests_on_added_by_id"
    t.index ["organization_id"], name: "index_pull_requests_on_organization_id"
    t.index ["task_id", "url"], name: "index_pull_requests_on_task_id_and_url", unique: true
    t.index ["task_id"], name: "index_pull_requests_on_task_id"
  end

  create_table "role_permissions", force: :cascade do |t|
    t.bigint "role_id", null: false
    t.bigint "permission_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["permission_id"], name: "index_role_permissions_on_permission_id"
    t.index ["role_id", "permission_id"], name: "index_role_permissions_on_role_id_and_permission_id", unique: true
    t.index ["role_id"], name: "index_role_permissions_on_role_id"
  end

  create_table "roles", force: :cascade do |t|
    t.bigint "organization_id"
    t.string "name", null: false
    t.string "key", null: false
    t.text "description"
    t.boolean "system", default: false, null: false
    t.integer "rank", default: 100, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_roles_on_system_key", unique: true, where: "(organization_id IS NULL)"
    t.index ["organization_id", "key"], name: "index_roles_on_org_and_key", unique: true, where: "(organization_id IS NOT NULL)"
    t.index ["organization_id"], name: "index_roles_on_organization_id"
  end

  create_table "sprints", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "project_id", null: false
    t.bigint "created_by_id", null: false
    t.string "name", null: false
    t.text "goal"
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.string "state", default: "planned", null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_sprints_on_created_by_id"
    t.index ["organization_id"], name: "index_sprints_on_organization_id"
    t.index ["project_id", "name"], name: "index_sprints_on_project_id_and_name", unique: true
    t.index ["project_id"], name: "index_sprints_on_project_id"
    t.index ["project_id"], name: "index_sprints_one_active_per_project", unique: true, where: "((state)::text = 'active'::text)"
    t.check_constraint "end_date >= start_date", name: "sprints_dates_order"
    t.check_constraint "state::text = ANY (ARRAY['planned'::character varying, 'active'::character varying, 'completed'::character varying]::text[])", name: "sprints_state_valid"
  end

  create_table "task_assignees", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "task_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_task_assignees_on_organization_id"
    t.index ["task_id", "user_id"], name: "index_task_assignees_on_task_id_and_user_id", unique: true
    t.index ["task_id"], name: "index_task_assignees_on_task_id"
    t.index ["user_id"], name: "index_task_assignees_on_user_id"
  end

  create_table "task_categories", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.string "color", default: "indigo", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "name"], name: "index_task_categories_on_organization_id_and_name", unique: true
    t.index ["organization_id"], name: "index_task_categories_on_organization_id"
  end

  create_table "task_dependencies", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "task_id", null: false
    t.bigint "depends_on_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["depends_on_id"], name: "index_task_dependencies_on_depends_on_id"
    t.index ["organization_id"], name: "index_task_dependencies_on_organization_id"
    t.index ["task_id", "depends_on_id"], name: "index_task_dependencies_on_task_id_and_depends_on_id", unique: true
    t.index ["task_id"], name: "index_task_dependencies_on_task_id"
    t.check_constraint "task_id <> depends_on_id", name: "task_dependencies_not_self"
  end

  create_table "task_labels", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "task_id", null: false
    t.bigint "label_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["label_id"], name: "index_task_labels_on_label_id"
    t.index ["organization_id"], name: "index_task_labels_on_organization_id"
    t.index ["task_id", "label_id"], name: "index_task_labels_on_task_id_and_label_id", unique: true
    t.index ["task_id"], name: "index_task_labels_on_task_id"
  end

  create_table "task_statuses", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.string "category", default: "todo", null: false
    t.string "color", default: "slate", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "name"], name: "index_task_statuses_on_organization_id_and_name", unique: true
    t.index ["organization_id"], name: "index_task_statuses_on_organization_id"
  end

  create_table "task_watchers", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "task_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_task_watchers_on_organization_id"
    t.index ["task_id", "user_id"], name: "index_task_watchers_on_task_id_and_user_id", unique: true
    t.index ["task_id"], name: "index_task_watchers_on_task_id"
    t.index ["user_id"], name: "index_task_watchers_on_user_id"
  end

  create_table "tasks", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "project_id", null: false
    t.bigint "parent_id"
    t.bigint "reporter_id", null: false
    t.bigint "task_status_id", null: false
    t.bigint "task_category_id"
    t.integer "number", null: false
    t.string "title", null: false
    t.text "description"
    t.string "task_type", default: "task", null: false
    t.string "priority", default: "medium", null: false
    t.date "start_date"
    t.date "due_date"
    t.decimal "hours_required", precision: 10, scale: 2
    t.integer "position", default: 0, null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "epic_id"
    t.decimal "qa_hours_required", precision: 10, scale: 2
    t.bigint "qa_assignee_id"
    t.datetime "qa_assigned_at"
    t.string "qa_result"
    t.datetime "qa_completed_at"
    t.bigint "sprint_id"
    t.datetime "verification_requested_at"
    t.datetime "verified_at"
    t.index ["epic_id"], name: "index_tasks_on_epic_id"
    t.index ["organization_id", "due_date"], name: "index_tasks_on_organization_id_and_due_date"
    t.index ["organization_id", "project_id", "position"], name: "index_tasks_for_board_order"
    t.index ["organization_id", "project_id", "task_status_id"], name: "idx_on_organization_id_project_id_task_status_id_c5456df813"
    t.index ["organization_id"], name: "index_tasks_on_organization_id"
    t.index ["parent_id"], name: "index_tasks_on_parent_id"
    t.index ["project_id", "number"], name: "index_tasks_on_project_id_and_number", unique: true
    t.index ["project_id"], name: "index_tasks_on_project_id"
    t.index ["qa_assignee_id"], name: "index_tasks_on_qa_assignee_id"
    t.index ["reporter_id"], name: "index_tasks_on_reporter_id"
    t.index ["sprint_id"], name: "index_tasks_on_sprint_id"
    t.index ["task_category_id"], name: "index_tasks_on_task_category_id"
    t.index ["task_status_id"], name: "index_tasks_on_task_status_id"
    t.index ["title"], name: "index_tasks_on_title_trgm", opclass: :gin_trgm_ops, using: :gin
    t.check_constraint "due_date IS NULL OR start_date IS NULL OR due_date >= start_date", name: "tasks_dates_order"
    t.check_constraint "parent_id IS NULL OR parent_id <> id", name: "tasks_not_own_parent"
  end

  create_table "time_entries", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "project_id", null: false
    t.bigint "task_id", null: false
    t.bigint "user_id", null: false
    t.datetime "started_at", null: false
    t.datetime "ended_at"
    t.integer "minutes"
    t.string "note"
    t.string "source", default: "manual", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "phase", default: "dev", null: false
    t.index ["organization_id", "project_id", "started_at"], name: "idx_on_organization_id_project_id_started_at_239e11b70c"
    t.index ["organization_id", "user_id", "started_at"], name: "idx_on_organization_id_user_id_started_at_eeb64f20f7"
    t.index ["organization_id"], name: "index_time_entries_on_organization_id"
    t.index ["project_id"], name: "index_time_entries_on_project_id"
    t.index ["task_id", "phase"], name: "index_time_entries_on_task_id_and_phase"
    t.index ["task_id"], name: "index_time_entries_on_task_id"
    t.index ["user_id"], name: "index_time_entries_on_user_id"
    t.index ["user_id"], name: "index_time_entries_one_running_per_user", unique: true, where: "(ended_at IS NULL)"
    t.check_constraint "ended_at IS NULL OR ended_at >= started_at", name: "time_entries_end_after_start"
    t.check_constraint "minutes IS NULL OR minutes >= 0", name: "time_entries_minutes_positive"
    t.check_constraint "phase::text = ANY (ARRAY['dev'::character varying, 'qa'::character varying, 'verify'::character varying]::text[])", name: "time_entries_phase_valid"
  end

  create_table "uploads", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "user_id", null: false
    t.bigint "blob_id"
    t.string "target_type", null: false
    t.bigint "target_id", null: false
    t.string "attachment_name", null: false
    t.string "filename", null: false
    t.bigint "byte_size", default: 0, null: false
    t.string "status", default: "queued", null: false
    t.string "error"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["blob_id"], name: "index_uploads_on_blob_id"
    t.index ["organization_id"], name: "index_uploads_on_organization_id"
    t.index ["target_type", "target_id", "status"], name: "index_uploads_on_target_type_and_target_id_and_status"
    t.index ["user_id", "status"], name: "index_uploads_on_user_id_and_status"
    t.index ["user_id"], name: "index_uploads_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.string "first_name", null: false
    t.string "last_name", null: false
    t.string "username", null: false
    t.string "phone"
    t.string "department"
    t.string "designation"
    t.string "time_zone"
    t.boolean "super_admin", default: false, null: false
    t.jsonb "preferences", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index "lower((username)::text)", name: "index_users_on_lower_username", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "activity_logs", "organizations"
  add_foreign_key "activity_logs", "users"
  add_foreign_key "comment_mentions", "comments"
  add_foreign_key "comment_mentions", "organizations"
  add_foreign_key "comment_mentions", "users"
  add_foreign_key "comments", "comments", column: "parent_id"
  add_foreign_key "comments", "organizations"
  add_foreign_key "comments", "tasks"
  add_foreign_key "comments", "users"
  add_foreign_key "custom_fonts", "organizations"
  add_foreign_key "custom_fonts", "users", column: "created_by_id"
  add_foreign_key "epics", "organizations"
  add_foreign_key "epics", "projects"
  add_foreign_key "epics", "users", column: "created_by_id"
  add_foreign_key "exports", "organizations"
  add_foreign_key "exports", "users"
  add_foreign_key "invitations", "organizations"
  add_foreign_key "invitations", "roles"
  add_foreign_key "invitations", "users", column: "invited_by_id"
  add_foreign_key "labels", "organizations"
  add_foreign_key "memberships", "organizations"
  add_foreign_key "memberships", "roles"
  add_foreign_key "memberships", "users"
  add_foreign_key "notifications", "organizations"
  add_foreign_key "notifications", "tasks"
  add_foreign_key "notifications", "users", column: "actor_id"
  add_foreign_key "notifications", "users", column: "recipient_id"
  add_foreign_key "project_categories", "organizations"
  add_foreign_key "project_memberships", "organizations"
  add_foreign_key "project_memberships", "projects"
  add_foreign_key "project_memberships", "users"
  add_foreign_key "project_tags", "organizations"
  add_foreign_key "project_tags", "projects"
  add_foreign_key "projects", "organizations"
  add_foreign_key "projects", "project_categories"
  add_foreign_key "projects", "users", column: "project_manager_id"
  add_foreign_key "pull_requests", "organizations"
  add_foreign_key "pull_requests", "tasks"
  add_foreign_key "pull_requests", "users", column: "added_by_id"
  add_foreign_key "role_permissions", "permissions"
  add_foreign_key "role_permissions", "roles"
  add_foreign_key "roles", "organizations"
  add_foreign_key "sprints", "organizations"
  add_foreign_key "sprints", "projects"
  add_foreign_key "sprints", "users", column: "created_by_id"
  add_foreign_key "task_assignees", "organizations"
  add_foreign_key "task_assignees", "tasks"
  add_foreign_key "task_assignees", "users"
  add_foreign_key "task_categories", "organizations"
  add_foreign_key "task_dependencies", "organizations"
  add_foreign_key "task_dependencies", "tasks"
  add_foreign_key "task_dependencies", "tasks", column: "depends_on_id"
  add_foreign_key "task_labels", "labels"
  add_foreign_key "task_labels", "organizations"
  add_foreign_key "task_labels", "tasks"
  add_foreign_key "task_statuses", "organizations"
  add_foreign_key "task_watchers", "organizations"
  add_foreign_key "task_watchers", "tasks"
  add_foreign_key "task_watchers", "users"
  add_foreign_key "tasks", "epics", on_delete: :nullify
  add_foreign_key "tasks", "organizations"
  add_foreign_key "tasks", "projects"
  add_foreign_key "tasks", "sprints", on_delete: :nullify
  add_foreign_key "tasks", "task_categories"
  add_foreign_key "tasks", "task_statuses"
  add_foreign_key "tasks", "tasks", column: "parent_id"
  add_foreign_key "tasks", "users", column: "qa_assignee_id", on_delete: :nullify
  add_foreign_key "tasks", "users", column: "reporter_id"
  add_foreign_key "time_entries", "organizations"
  add_foreign_key "time_entries", "projects"
  add_foreign_key "time_entries", "tasks"
  add_foreign_key "time_entries", "users"
  add_foreign_key "uploads", "active_storage_blobs", column: "blob_id", on_delete: :nullify
  add_foreign_key "uploads", "organizations"
  add_foreign_key "uploads", "users"
end
