# Capistrano settings shared by every stage. Per-server values come from the environment so nothing private lives in git:
#   DEPLOY_USER (default "deploy"), DEPLOY_HOST, DEPLOY_PATH (default /var/www/tasku), DEPLOY_BRANCH (default "main"),
#   DEPLOY_PORT (SSH port, default 22).
lock "~> 3.19"

set :application, "tasku"
set :repo_url, "https://github.com/iamsudhirv/TMS.git" # private repo? use git@github.com:iamsudhirv/TMS.git and add a deploy key on the server
set :branch, ENV.fetch("DEPLOY_BRANCH", "main")
set :deploy_to, ENV.fetch("DEPLOY_PATH", "/var/www/tasku")
set :keep_releases, 5
set :pty, false
set :log_level, :info

# Ruby comes from rvm on the server (user install in ~/.rvm); the version is read from .ruby-version.
set :rvm_type, :user
set :rvm_ruby_version, File.read(".ruby-version").strip

set :rails_env, "production"
set :bundle_without, "development test"
set :migration_role, :app

# Kept between releases: the master key and the .env with database/Redis/SMTP secrets (both created once by hand, see the guide),
# plus logs, pids and Active Storage's local files.
append :linked_files, "config/master.key"
append :linked_dirs, "log", "tmp/pids", "tmp/cache", "tmp/sockets", "storage"
