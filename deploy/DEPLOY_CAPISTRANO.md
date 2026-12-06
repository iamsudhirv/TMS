# Capistrano deploy (no Docker) — issues.anione.in

Server: Ubuntu, Puma on 127.0.0.1:3010 behind nginx, Sidekiq as its own systemd service, Postgres + Redis on the same box.
anione.in's Sidekiq is untouched: Tasku uses a **separate Redis DB number** (`/5`) and its own service name (`tasku-worker`).

## 1. One-time server setup (as a sudo user)
```bash
sudo adduser --disabled-password deploy
sudo apt install -y git build-essential libpq-dev libyaml-dev libssl-dev zlib1g-dev libvips redis-server postgresql
sudo mkdir -p /var/www/tasku && sudo chown deploy: /var/www/tasku
# Postgres
sudo -u postgres psql -c "CREATE USER tasku WITH PASSWORD 'CHANGE_ME';"
sudo -u postgres createdb -O tasku tasku_production   # check config/database.yml for the exact db names
```
As `deploy`: install rvm (user install, `~/.rvm`), then `rvm install $(cat .ruby-version)` (`.ruby-version` here says `ruby-4.0.10`) and `gem install bundler`.
Check the wrapper the systemd units use exists: `ls ~/.rvm/wrappers/$(cat .ruby-version)/bundle` (if not: `rvm wrapper $(cat .ruby-version)`; the units expect `~/.rvm/wrappers/ruby-4.0.10/bundle`, so adjust them if the path differs).
Add your SSH key to `deploy`'s `authorized_keys`. If the GitHub repo is private, add a deploy key on the server and change `repo_url` to the `git@github.com:` form.

## 2. Services and nginx
```bash
sudo cp deploy/capistrano/tasku-web.service deploy/capistrano/tasku-worker.service /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable tasku-web tasku-worker
sudo cp deploy/capistrano/sudoers-tasku /etc/sudoers.d/tasku   # lets `deploy` restart only these two services
sudo cp deploy/nginx/issues.anione.in.conf /etc/nginx/sites-available/ && sudo ln -s /etc/nginx/sites-available/issues.anione.in.conf /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
```
Edit `User=`/paths in the unit files if your user or rbenv path differs.

## 3. Shared secrets (once)
```bash
mkdir -p /var/www/tasku/shared/config
# .env from deploy/capistrano/env.example (chmod 600), and the master key:
echo 'KEY' > /var/www/tasku/shared/config/master.key && chmod 600 /var/www/tasku/shared/config/master.key
```

## 4. Deploy (from your Mac)
Commit and push first (Capistrano deploys from git, not your working folder).
```bash
bundle exec cap production deploy --dry-run
DEPLOY_HOST=<server-ip> DEPLOY_USER=deploy bundle exec cap production deploy
```
Useful: `cap production tasku:status`, `cap production tasku:restart`, `cap production deploy:rollback`.
Migrations and asset precompile run automatically; the services restart after each release.

## 5. Load existing data (optional, once)
Use `deploy/migrate_dev_data.sh export` locally (re-export; the dump in `deploy/out/` is stale), copy the dump to the server, then:
```bash
pg_restore --no-owner --role=tasku -d tasku_production --clean --if-exists tasku.dump
```
Do this before the first real use, then run a deploy so migrations are current.
