# Tasku – Architecture & Progress

Multi-tenant project management SaaS. Rails 8.1 · Ruby 4.0 · PostgreSQL · Hotwire · Bootstrap 5 · Devise · Pundit · Sidekiq.

## 1. Tenancy model

* `Organization` is the tenant root. Every tenant-owned table carries `organization_id` (NOT NULL, FK, indexed).
* A `User` is a global identity (Devise). Access to an organization is granted by a `Membership`
  (`user`, `organization`, `role`, `status`). One user may belong to several organizations.
* **Tenant context is never taken from params.** `Current.organization` is resolved in
  `ApplicationController#set_current_tenant` from `session[:organization_id]`, and only accepted
  if the signed-in user has an *active* membership in that organization. Otherwise it falls back to
  the user's first active membership.
* `Tenant::Scoped` concern (included in every tenant model):
  * `belongs_to :organization`
  * `default_scope` filters by `Current.organization_id` — a record from another tenant cannot be
    loaded through normal queries, including `find` from a URL, jobs (which must set `Current.organization`
    through `Tenant.with(org) { }`) and Active Storage proxies (authorised via the owning record).
  * Forces `organization_id` from `Current.organization` on create; raises if there is no tenant context.
  * Tenant-owned foreign keys are validated to belong to the same organization.
* Cross-tenant requests therefore return **404**, not 403 (no information leak).

## 2. RBAC

* `permissions` (global catalogue, string `key` like `projects.create`), `roles` (system roles have
  `organization_id NULL`; custom roles are per-org), `role_permissions` join.
* Default roles (seeded by `Rbac::Seeder`): Super Admin, Organization Admin, Project Manager,
  Team Lead, Team Member, QA / Tester, Viewer.
* Org-level capability is `membership.role.permissions`. `User#super_admin?` is a platform flag.
* Project-level role lives on `project_memberships.project_role`; policies combine org permission and project role.
* All access checks go through Pundit (`verify_authorized` / `verify_policy_scoped` enforced in `ApplicationController`).

## 3. Layering

| Layer | Responsibility |
|---|---|
| Controllers | thin: authenticate → authorize → call service/model → respond (HTML + Turbo Stream) |
| Models | associations, validations, scopes, small domain methods |
| Services (`app/services/<domain>/`) | multi-step workflows in transactions (registration, invitations, task moves, timers, reports) |
| Policies | all authorization decisions and `Scope`s |
| Jobs (Sidekiq) | notification delivery, overdue reminders, exports |
| Stimulus | kanban DnD, timer, dropdowns, filters, sidebar, charts, calendar |

## 4. Database (PostgreSQL)

Identity: `organizations, users, memberships, roles, permissions, role_permissions, invitations`  
Projects: `projects, project_memberships, project_categories, project_statuses, project_tags`  
Tasks: `tasks (parent_id, ltree-free adjacency list), task_assignees, task_categories, task_statuses, labels, task_labels, task_dependencies, task_watchers`  
Collaboration: `comments, comment_mentions, comment_revisions, activity_logs, active_storage_*`  
Time: `time_entries (running timer = row with ended_at NULL, partial unique index per user)`  
Notifications: `notifications, notification_preferences`  
Later: `custom_fields, custom_field_values, task_templates, project_templates, sprints, sprint_tasks, approval_requests, saved_filters`

Conventions: UUID `public_id`‑style exposure is not needed because the tenant default scope plus
policies prevent enumeration; integer PKs are kept for index performance. Composite uniqueness is always
scoped by `organization_id` (e.g. `projects(organization_id, code)`).

## 5. Frontend

Propshaft + importmap, Dart Sass (`app/assets/stylesheets`), Bootstrap 5 (SCSS source, themed with the
indigo brand variables), Lucide icons (inlined SVG helper — no CDN runtime dependency), Chart.js via importmap pin.
Layout: collapsible Evergreen sidebar, top bar with search + notifications + user menu, breadcrumbs, page header actions, toast container (Turbo Stream target).

## 6. Progress checklist

- [x] Phase 0 – toolchain, gems, architecture doc
- [x] Phase 1 – foundation: auth, org registration, tenancy, RBAC, user mgmt, invitations, design system, dashboard shell, specs (83 examples green)
  - Not yet done in Phase 1: system (Capybara) specs, global search box (disabled placeholder), email notification preferences are stored but not yet consumed
- [x] Phase 2 – projects: CRUD, archive/restore, members + project roles, categories, tags, visibility, overview, activity, settings, org dashboard figures (108 examples green)
  - Deferred: `project_statuses` table (statuses are a fixed list for now), project discussions, files (Phase 3), project timeline/Gantt/reports tabs (shown disabled), project-created notifications (Phase 4)
- [x] Phase 3 – tasks: CRUD, org-level statuses/categories/labels (Task settings), multiple assignees (project members only), subtasks (3 levels), dependencies with cycle prevention and completion blocking, watchers, comments with replies/@mentions/Turbo Streams, attachments (content-sniffed allow-list, 25 MB, authorised downloads), duplicate, filters/sort/CSV export, My tasks, project progress derived from tasks (149 examples green)
  - Deferred: mention/assignment/comment notifications (Phase 4), per-task custom fields and templates, bulk edit, project-level files page (files live on tasks)
- [x] Phase 4 – workflow: Kanban board (SortableJS drag-and-drop + no-JS "Move to" select, server-validated moves, per-user draggable cards), status transitions with blocked-task guard, activity log shows moves, in-app notifications (bell with live Turbo Stream updates, inbox, mark read) and preference-aware email via Sidekiq, due-soon/overdue reminder job (167 examples green)
  - Deferred: WIP limits, swimlanes, schedule for `bin/rails tasku:due_reminders` must be set up in the host (cron/Kamal), drag-and-drop not browser-tested (no browser access to localhost)
- [x] Phase 5 – month calendar (project + organization, with project deadlines), SVG Gantt (day/week/month scales, progress, dependency links, unscheduled list), time tracking (one running timer per person, manual entries "1h 30m", weekly timesheet + CSV, owner/admin delete, permission-scoped), reports (task analytics + hours, Chart.js with data-table fallbacks, `reports.view`), global search (projects, tasks incl. keys, comments, people; policy-scoped, LIKE-escaped) (198 examples green)
  - Deferred: drag-to-reschedule on calendar/Gantt, billable rates/approvals of timesheets, saved report filters, full-text/trigram search ranking; charts and SVG not browser-checked
- [x] Phase 6 – hardening: strict CSP (no inline JS/CSS), Permissions-Policy, session timeout, extra Rack::Attack throttles, anonymous route sweep + header/CSRF/lockout specs, Bullet N+1 guard (fixed 9 findings), trigram search indexes, SimpleCov (96 % lines, 90 % floor), form-level Capybara system specs, CI on rspec + Postgres/Redis, docker-compose + Kamal config, sidekiq-cron for reminders, Ruby 4.0.10, docs/DEPLOYMENT.md and docs/SECURITY.md (212 examples green, Brakeman 0 warnings, bundler-audit clean)
  - Bug fixed during Phase 6: registration and invitation-acceptance forms posted field names without the `organization[...]`/`user[...]` prefix (specs had posted params directly); now covered by system specs that submit the real forms
  - Remaining / not done: JS behaviour (board drag-and-drop, charts, timer ticking) is not browser-tested; 2FA/SSO; per-tenant rate limits; permission-checked avatar URLs; nothing committed to git
- [x] Post-launch polish – indigo→electric-blue brand (gradient buttons/progress/hero), white sidebar with colour-coded icon tiles, colourful calendar with shadows and status/priority colours, card-based forms, task count on the Tasks tab, tiny footer, public home page with animated square-grid background (`HomeController`, `layouts/landing`, `pages/_landing.scss`), pull-request links on tasks (`PullRequest`, up to 20 per task, http(s) only), task keys instead of huge selects (parent/dependency), pagination on comments, subtasks, project members, Gantt, timesheet and invitations, new logo + favicon set (227 examples green)
- [x] Organization profile edit mirrors the Organization page – Basics, Contact, Company details (legal name, tax ID, registration no., size, founded, fiscal year, support email) are editable; regional/schedule and defaults are shown read-only with a link to Settings
  - Open: Sidekiq-processed uploads (groundwork built, controllers still synchronous), attachments shown inside the task Description
- [x] Uploads via Sidekiq – task files, profile picture, organization logo and project logo are only stored + queued in the request (`Uploads::Stage`: count/size/extension checks, blob + `uploads` row); `AttachUploadJob` sniffs the real type, re-checks permission, attaches and records done/failed (failure → `upload_failed` notification). Task page polls its own pending/failed rows (`Tasks::UploadsController`, `upload_poll`); `UploadCleanupJob` times out stuck rows. One shared UI (`shared/_upload_field` + `dropzone` controller) with image thumbnails previewed before saving. Organization edit page is wider; the logo shows in the Organization hero and sidebar. (389 examples green)
- [x] Epics – project-level grouping of tasks (`epics`, `tasks.epic_id`, project tab, cards with progress from the tasks inside, detail page, task form/sidebar field, list filter, `EpicPolicy` on `tasks.update`/`tasks.delete`). Each organization names it itself (Organization settings → Naming: `epic_label` / `epic_label_plural`, default Epic/Epics; helpers `epic_label`, `epics_label`). Deleting an epic keeps its tasks.
- [x] Stories – Epic → Story → Tasks. A story is a top-level task of type `story` (cannot be a subtask) whose subtasks are its tasks; tasks always take their parent's epic (and move with it). Epic progress counts the work inside stories, not the story container. Epic page lists stories with progress plus tasks without a story. Organizations rename it in Settings → Naming (`story_label` / `story_label_plural`, default Story/Stories). (413 examples green)
- [x] Board PR links – cards show their pull request links (external, `noopener`); cards in a PR-stage status (name matches PR / pull request / merge request) without a link show "Add PR link", which opens one shared Bootstrap popup (`pr-modal` controller) that posts to `Tasks::PullRequestsController#create` and returns to the board.
- [x] Text size & weight – `UiFont::SIZES` / `WEIGHTS`; organization default on the Fonts page (`PATCH /fonts/appearance`, live preview, applies on save), personal override under Preferences; applied through `<html data-size data-weight>` (CSP-safe classes, forms use `turbo: false` because Turbo only swaps `<body>`). (425 examples green)
- [x] Unified ticket lifecycle & effort – one ticket carries Development and QA: `time_entries.phase` (dev/qa), `tasks.qa_assignee_id / qa_hours_required / qa_assigned_at / qa_result / qa_completed_at`. `Qa::HandOver` (assign / reassign → "Ready for QA", approve → Done, send back → development) writes every step to the ticket history; `Tasks::Effort` computes estimate / actual / variance per phase, totals and each person's contribution (efforts are read from the work log, so reassigning never loses hours). Ticket page has an Effort panel (+ Assign to QA, Approve, Send back); `Reports::Effort` + `/effort` (and per project) give team, employee, project and over-estimate views for a date range. Sprint level = a date range (there is no Sprint entity yet). (443 examples green)
- [x] Sprints – `sprints` (planned → active → completed, one active per project), `tasks.sprint_id` (subtasks follow their parent like epics). Sprints tab: list, sprint page (goal, progress, burndown, tasks, backlog picker, Dev + QA effort estimate vs actual), start / complete (unfinished work → backlog or a planned sprint via `Sprints::Complete` / `Sprints::Assign`), sprint field on the task form/page, sprint filter on the task list and board, sprint selector on the effort report. The effort report now lists every member (zero rows included). My tasks has two tabs: assigned to me / created by me. (458 examples green)
- [x] Reporter verification & lifecycle owners – a ticket now runs Dev → QA → Reporter verification → Closed. `Qa::HandOver.approve` hands the ticket to its reporter (status "Reporter Verification", `tasks.verification_requested_at`); the reporter (or an editor) verifies & closes (`verified_at`) or reopens it to development (`Qa::HandOver.verify / reopen`, routes `verify` / `reopen`). `time_entries.phase` gained `verify`; `Task#stage`, `#current_owners`, `#phase_for(user)` decide who holds the ticket and which effort a person's time counts toward. The ticket's lifecycle card shows the stepper, current owner and per-phase Dev / QA / Verify hours; reports, sprint effort and CSV export include verification (variance stays Dev + QA vs estimate). "Assigned to me" also lists tickets in your QA or verification turn; the board marks tickets waiting on the reporter. Board: Ready for QA asks who should QA when none is set, plus a List view with selectable columns.
- [x] Analytics: team performance scorecard on `/effort` – `Reports::Performance` turns each member's assigned tickets (done / in progress / pending / on hold / overdue, finish rate, on-time rate, average days, sent-back rate, estimate accuracy) into a 0–100 score, a 1–5 rating, a recommendation (promote / consider / meets / improve / at risk) and an indicative increment (0–20%, capped when reliability is poor); people with fewer than 3 tickets are not rated. Shown only to people with `time.view_all`; highlights promotion candidates, increments and who needs attention; CSV download (`/effort.csv`, `Reports::PerformanceCsv`). `rake tasku:demo_effort` (development only) logs demo work on assigned tickets so the report has data.
