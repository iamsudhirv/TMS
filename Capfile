# Capistrano 3 (plain-server deploys; see deploy/DEPLOY_CAPISTRANO.md). Docker/Kamal remain the other supported path.
require "capistrano/setup"
require "capistrano/deploy"
require "capistrano/scm/git"
install_plugin Capistrano::SCM::Git

require "capistrano/rbenv"
require "capistrano/bundler"
require "capistrano/rails/assets"
require "capistrano/rails/migrations"

Dir.glob("lib/capistrano/tasks/*.rake").each { |task| import task }
