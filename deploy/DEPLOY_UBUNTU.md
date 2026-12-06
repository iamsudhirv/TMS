# Deploy Tasku on Ubuntu (issues.anione.in)

Runs next to the existing anione.in app: Tasku gets its own Postgres, Redis and Sidekiq in Docker, and the host's nginx
proxies `issues.anione.in` to it. Nothing is shared with anione.in's Sidekiq/Redis.

## 1. One-time server setup
```bash
curl -fsSL https://get.docker.com | sudo sh && sudo usermod -aG docker $USER   # then log out/in
free -h        # expect >= 2 GB available for Tasku; ss -ltn | grep 3010  -> must print nothing (else change WEB_PORT)
```

## 2. Put the code on the server
```bash
sudo mkdir -p /opt/tasku && sudo chown $USER /opt/tasku
rsync -a --exclude .git --exclude log --exclude tmp --exclude coverage --exclude node_modules ./ user@server:/opt/tasku/
```
(or `git clone` there). Do **not** copy `config/master.key` with rsync into git; put its value in `.env`.

## 3. Configure
```bash
cd /opt/tasku && cp deploy/.env.production.example .env && chmod 600 .env && nano .env
```

## 4. Start
```bash
docker compose up -d --build            # first build is slow on an old CPU (several minutes)
docker compose exec web bin/rails db:seed
docker compose ps && curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:3010/up   # 200
```

## 5. nginx + HTTPS
```bash
sudo cp deploy/nginx/issues.anione.in.conf /etc/nginx/sites-available/issues.anione.in
sudo ln -s /etc/nginx/sites-available/issues.anione.in /etc/nginx/sites-enabled/
sudo certbot --nginx -d issues.anione.in     # needs public DNS; skip if you use an internal certificate
sudo nginx -t && sudo systemctl reload nginx
```
DNS: an A record `issues.anione.in` -> the server's IP.

## 6. First login
Open `https://issues.anione.in/register` to create the first organization, then make yourself platform admin:
```bash
docker compose exec web bin/rails runner 'User.find_by!(email: "you@example.com").update!(super_admin: true)'
```
After checking the browser console for CSP warnings, set `CSP_REPORT_ONLY=0` in `.env` and `docker compose up -d`.

## Operations
- Logs: `docker compose logs -f web worker`; Sidekiq UI: `https://issues.anione.in/sidekiq` (platform admins).
- Update: pull/rsync new code, `docker compose up -d --build` (db:prepare runs automatically).
- Daily backup (cron): `docker compose exec -T db pg_dump -U tasku -Fc tasku_production > /backup/tasku-$(date +%F).dump`, and back up the `storage` volume and `.env`.
- Moving the current dev data (users, ANI01 issues): dump only what you need from `tasku_development` and restore into `tasku_production`; it is not copied automatically.
