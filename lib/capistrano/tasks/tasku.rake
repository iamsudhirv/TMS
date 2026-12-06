# Tasku-specific deploy steps. Puma and Sidekiq run as systemd services (tasku-web, tasku-worker; units in deploy/capistrano/).
namespace :tasku do
  desc "Load the shared .env (secrets) for rake tasks that touch the database"
  task :load_env do
    on roles(:app) do
      SSHKit.config.command_map.prefix[:rake].unshift("set -a; . #{shared_path}/.env; set +a;")
    end
  end

  desc "Fail early when the one-time server setup (shared .env and master key) is missing"
  task :check do
    on roles(:app) do
      %w[.env config/master.key].each do |file|
        unless test("[ -f #{shared_path}/#{file} ]")
          abort "Missing #{shared_path}/#{file} on the server. See deploy/DEPLOY_CAPISTRANO.md (step 3)."
        end
      end
    end
  end

  %w[restart status].each do |action|
    desc "#{action.capitalize} the web and worker services"
    task action.to_sym do
      on roles(:app) do
        if action == "restart"
          execute :sudo, "systemctl", "restart", "tasku-web", "tasku-worker"
        else
          execute :sudo, "systemctl", "--no-pager", "status", "tasku-web", "tasku-worker", raise_on_non_zero_exit: false
        end
      end
    end
  end

  desc "Open a Rails console on the server (run: cap production tasku:console)"
  task :console do
    on roles(:app) do |host|
      exec "ssh -t #{host.user}@#{host.hostname} 'cd #{current_path} && source ~/.rvm/scripts/rvm && set -a && . #{shared_path}/.env && set +a && RAILS_ENV=production bundle exec rails console'"
    end
  end
end

before "deploy:starting", "tasku:check"
before "deploy:compile_assets", "tasku:load_env"
before "deploy:migrate", "tasku:load_env"
after "deploy:published", "tasku:restart"
