# Tasku

Multi-tenant project management SaaS built with Rails 8.1, PostgreSQL, Hotwire (Turbo + Stimulus), Bootstrap 5,
Devise, Pundit and Sidekiq. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for design and the progress checklist.

## Requirements
Ruby 4.0.10 (see `.ruby-version`), PostgreSQL 14+ (with `pg_trgm`), Redis 6+, libvips for image variants.

## Setup
```bash
bundle install
bin/rails db:create db:migrate db:seed   # seeds permissions, system roles and (development only) demo data
bin/rails dartsass:build
bin/dev                                  # web + CSS watcher + Sidekiq (Procfile.dev)
```
Demo login (development): `admin@acme.test` / `password1234`. Platform admin: `root@tasku.test` (same password).
Sidekiq UI is at `/sidekiq` (platform admins only).

## Tests and linting
```bash
bundle exec rspec          # 212 examples; Bullet fails on N+1 queries; coverage floor 90 % (report in coverage/)
bundle exec rubocop
bundle exec brakeman
bundle exec bundle-audit check --update
```

## Tenancy in one paragraph
Every tenant-owned model includes `Tenant::Scoped`, which filters by `Current.organization` and returns nothing when
no tenant is set. The tenant is resolved from the signed-in user's active membership (`TenantContext`), never from params.
Jobs and scripts must wrap work in `Tenant.with(organization) { … }`.

## Features
Organizations with RBAC (7 system roles + custom roles), invitations, projects with members and visibility, tasks (subtasks,
dependencies, labels, assignees, comments with mentions, attachments), Kanban board, calendar, Gantt, time tracking and
timesheets, reports, global search, notifications (in-app + email) and an audit log.

## Production
See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) (Docker Compose, Kamal, backups, scheduled jobs, ops checklist) and
[docs/SECURITY.md](docs/SECURITY.md) (tenant isolation, authorization, headers, uploads, known limits).
