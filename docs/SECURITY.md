# Security overview

## Tenant isolation (the core guarantee)
* Every tenant table has `organization_id NOT NULL` + FK and includes `Tenant::Scoped`: a fail-closed `default_scope` (no tenant ⇒ no rows),
  forced `organization_id` on create, and same-organization validation for cross-references (project/status/category/assignee/parent…).
* The tenant comes from the signed-in user's active membership, never from params; submitted `organization_id`, `project_id`, `reporter_id` are ignored.
* Records are always loaded through a policy scope, so another organization's or a hidden project's records are **404**, not 403.
* Active Storage attachments are not tenant-scoped by Rails, so task files are only reachable through `Tasks::AttachmentsController`, which proves ownership via the task.
* Jobs run inside `Tenant.with(org)` and context is reset per job.

## Authorization
Pundit on every action (`verify_authorized` / `verify_policy_scoped` fail the request if a controller forgets). Permissions come from roles
(system + per-organization custom); project roles (viewer, member, …), archived projects and private visibility further restrict writes and reads.
`spec/requests/security_spec.rb` sweeps every route anonymously and `tenant_isolation_spec`/feature specs cover cross-tenant access.

## Authentication and sessions
Devise: 10+ char passwords, lockable (10 attempts / 1 h), paranoid mode (no account enumeration), idle timeout (12 h, `SESSION_TIMEOUT_HOURS`),
secure + HttpOnly + SameSite cookies, invitation tokens stored as SHA-256 digests with 7-day expiry.
Rack::Attack throttles login (per IP and email), password reset, registration, invitation acceptance, search, uploads, CSV exports and overall request rate.

## Browser hardening
Strict CSP (`script-src`/`style-src` self + nonce, plus Google Fonts for Instrument Sans: `fonts.googleapis.com` styles and `fonts.gstatic.com` fonts — the only third-party hosts allowed; no inline handlers or style attributes, `frame-ancestors 'none'`, `object-src 'none'`), HSTS and
forced HTTPS in production, `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy`, CSRF protection on all non-GET requests.
User text is escaped (comments render through `h` before mention highlighting); CSV exports neutralise formula injection.

## Uploads
Type detected from content (Marcel), allow-listed (no HTML/SVG/executables), 25 MB limit, downloads force `Content-Disposition: attachment`
(inline only for raster images and PDF on request). Images (avatars/logos) are re-encoded through libvips variants.

## Supply chain and CI
`bundler-audit`, `importmap audit`, Brakeman, RuboCop (omakase) and the full RSpec suite (with Bullet failing on N+1 queries and a 90 % coverage floor) run in CI.

## Known limits / follow-ups
* Avatar and logo URLs are signed but not permission-checked (low sensitivity); switch to proxied authorised routes if that matters to you.
* No 2FA/SSO yet. No per-tenant rate limits or data-residency controls. No malware scanning of uploads.
* Audit log records changes to core records; reads are not logged.
* JavaScript behaviour (drag-and-drop board, charts) is covered by server-side specs only; run a browser pass before releases.
* Charts use Highcharts in styled mode (no inline styles, CSP-safe), vendored in `vendor/javascript`. Highcharts is free for non-commercial use; **commercial use requires a Highsoft licence** (and removing the "Highcharts.com" credit requires one too). A headless-Chrome spec (`spec/system/charts_spec.rb`) fails on any CSP violation or console error.
