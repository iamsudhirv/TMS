# Deploying Tasku

Tasku is one Rails app plus a Sidekiq worker, PostgreSQL 14+ and Redis 6+. Three supported paths: Docker Compose
(single host), Kamal (one or more hosts), or any platform that runs the `Dockerfile`.

## Environment
| Variable | Required | Purpose |
|---|---|---|
| `RAILS_MASTER_KEY` | yes | decrypts `config/credentials.yml.enc` (`config/master.key`, never commit) |
| `TASKU_DATABASE_PASSWORD` / `DATABASE_URL` | yes | PostgreSQL credentials (`DATABASE_HOST` for the host) |
| `REDIS_URL` | yes | Sidekiq, cache and Action Cable |
| `APP_HOST` | yes | host used in email links (`https://APP_HOST`) |
| `MAILER_FROM`, `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` | for email | invitations and notifications |
| `SESSION_TIMEOUT_HOURS` | no (12) | idle session expiry |
| `CSP_REPORT_ONLY=1` | no | log CSP violations instead of enforcing (use while verifying a new deployment) |
| `RAILS_LOG_LEVEL`, `SIDEKIQ_CONCURRENCY`, `RAILS_MAX_THREADS` | no | tuning |

## Docker Compose (single host)
```bash
cp .env.example .env            # fill in the values above
docker compose up -d --build
docker compose exec web bin/rails db:seed   # idempotent: permissions + system roles (no demo data in production)
```
Terminate TLS in front of port 3000 (Caddy, nginx, cloud LB) and forward `X-Forwarded-Proto: https`; the app forces HTTPS.
`/up` is the health check (exempt from the HTTPS redirect). The first request to `/register` creates the first organization;
mark a platform admin with `bin/rails runner 'User.find_by!(email: "you@example.com").update!(super_admin: true)'`.

## Kamal
Edit `config/deploy.yml` (hosts, registry, `APP_HOST`, proxy/SSL), export `TASKU_DATABASE_PASSWORD` and registry credentials, then:
```bash
bin/kamal setup      # first time: installs Docker, boots Postgres + Redis accessories, deploys web + worker
bin/kamal deploy     # subsequent releases (db:prepare runs in the entrypoint)
bin/kamal app logs -f
```

## Scheduled work
`DueRemindersJob` (due-soon / overdue notifications) is scheduled daily at 07:00 UTC by `sidekiq-cron` when the worker boots.
Run it by hand with `bin/rails tasku:due_reminders`. The worker **must** be running or no email/notification jobs are delivered.

## Storage and uploads
Files live in Active Storage (`config/storage.yml`). The default `local` service writes to the `storage` volume — back it up with the DB.
For multiple web hosts or ephemeral disks switch `config.active_storage.service` to S3/GCS/Azure. Task attachments are only served through
the app (`/attachments/:id`, permission-checked); avatars and project logos use Active Storage's signed, unguessable URLs.

## Backups and restore
```bash
pg_dump -Fc -h "$DATABASE_HOST" -U tasku tasku_production > tasku-$(date +%F).dump     # daily, keep 14+ days, copy off-host
pg_restore -c -d tasku_production tasku-YYYY-MM-DD.dump                                 # restore into a stopped app
```
Also back up the storage volume and `config/master.key`. Test a restore before you need it. Redis holds only jobs/cache/cable state (safe to lose queued jobs on a failed restore; re-run reminders).

## Upgrades and migrations
Deploys run `db:prepare` automatically. Migrations are written to be additive; for large tables add indexes with `algorithm: :concurrently` in a separate release.
Keep `.ruby-version`, the `Dockerfile` `RUBY_VERSION` and CI on the same patch release and upgrade Ruby promptly when security releases ship (CI runs `bundler-audit` and Brakeman on every push).

## Operations checklist
- [ ] HTTPS in front, HSTS on (production default)
- [ ] `RAILS_MASTER_KEY`, DB and SMTP secrets in a secrets manager, not in the repo
- [ ] Sidekiq worker running; `/sidekiq` visible to platform admins only
- [ ] Daily DB backups + restore tested
- [ ] SMTP verified (send an invitation to yourself)
- [ ] Log shipping / error tracking attached (stdout logs are structured per request; params are filtered)
- [ ] `CSP_REPORT_ONLY=1` once after first deploy, check the browser console for violations, then unset
