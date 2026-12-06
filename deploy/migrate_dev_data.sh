#!/usr/bin/env bash
# Moves the data of the local development database (users, memberships, roles, project, epics, issues, dependencies,
# uploaded files) to the production stack of docs/DEPLOY. Two steps:
#
#   1) on your Mac, in the project folder:     deploy/migrate_dev_data.sh export
#        -> writes deploy/out/tasku-data.dump and deploy/out/tasku-storage.tgz
#   2) copy deploy/out/ to /opt/tasku/deploy/out/ on the server (scp -r deploy/out user@server:/opt/tasku/deploy/), then there:
#        cd /opt/tasku && ADMIN_EMAIL=you@example.com deploy/migrate_dev_data.sh import
#
# The import REPLACES the production database with the dump, so run it on a fresh install (before people use it).
# It refuses to run when production already has users, unless FORCE=1; it always takes a backup of the current
# production database first. Needs the compose stack from docker-compose.yml (db is postgres:17 to match the dump).
set -euo pipefail

OUT="deploy/out"
DUMP="$OUT/tasku-data.dump"
FILES="$OUT/tasku-storage.tgz"
DEV_DB="${DEV_DB:-tasku_development}"
DC="docker compose"

export_data() {
  mkdir -p "$OUT"
  pg_dump -Fc --no-owner --no-privileges "$DEV_DB" -f "$DUMP"
  tar czf "$FILES" -C storage .
  echo "Exported $DEV_DB -> $DUMP ($(du -h "$DUMP" | cut -f1)) and $FILES ($(du -h "$FILES" | cut -f1))."
  echo "Next: scp -r $OUT user@server:/opt/tasku/deploy/   then on the server: ADMIN_EMAIL=you@example.com deploy/migrate_dev_data.sh import"
}

psql_prod() { $DC exec -T db psql -U tasku -d tasku_production -v ON_ERROR_STOP=1 -At "$@"; }

import_data() {
  [ -f "$DUMP" ] && [ -f "$FILES" ] || { echo "Missing $DUMP or $FILES (run the export step and copy deploy/out here)." >&2; exit 1; }
  [ -f .env ] || { echo "No .env here: run this from /opt/tasku after filling .env." >&2; exit 1; }

  $DC up -d db redis
  until $DC exec -T db pg_isready -U tasku -d tasku_production >/dev/null 2>&1; do sleep 2; done

  existing=$(psql_prod -c "select case when to_regclass('public.users') is null then 0 else (select count(*) from users) end")
  if [ "$existing" != "0" ] && [ "${FORCE:-0}" != "1" ]; then
    echo "Production already has $existing users. Refusing to overwrite; re-run with FORCE=1 if that is really what you want." >&2
    exit 1
  fi

  $DC stop web worker 2>/dev/null || true
  backup="$OUT/before-import-$(date +%Y%m%d-%H%M%S).dump"
  $DC exec -T db pg_dump -U tasku -Fc tasku_production > "$backup"
  echo "Backed up current production database to $backup"

  $DC exec -T db pg_restore -U tasku -d tasku_production --clean --if-exists --no-owner --no-privileges < "$DUMP"
  psql_prod -c "update ar_internal_metadata set value = 'production' where key = 'environment'"

  # Uploaded files (avatars, logos, fonts, attachments) go into the app's storage volume, owned by the rails user.
  tmp=$(mktemp -d); tar xzf "$FILES" -C "$tmp"
  $DC run --rm --no-deps -T --entrypoint "" -v "$tmp:/restore:ro" web sh -c 'cp -a /restore/. /rails/storage/'
  rm -rf "$tmp"

  $DC up -d   # the web entrypoint runs db:prepare, so pending migrations are applied
  if [ -n "${ADMIN_EMAIL:-}" ]; then
    until $DC exec -T web bin/rails runner 'puts :ready' >/dev/null 2>&1; do sleep 3; done
    $DC exec -T -e ADMIN_EMAIL="$ADMIN_EMAIL" web bin/rails runner "User.find_by!(email: ENV.fetch('ADMIN_EMAIL')).update!(super_admin: true)"
    echo "$ADMIN_EMAIL is now a platform admin."
  fi
  echo "Done. Users: $(psql_prod -c 'select count(*) from users'), tasks: $(psql_prod -c 'select count(*) from tasks')."
}

case "${1:-}" in
  export) export_data ;;
  import) import_data ;;
  *) echo "Usage: $0 export|import" >&2; exit 2 ;;
esac
