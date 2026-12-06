host = ENV.fetch("DEPLOY_HOST") { abort "Set DEPLOY_HOST (the server's name or IP), e.g. DEPLOY_HOST=203.0.113.10 cap production deploy" }
user = ENV.fetch("DEPLOY_USER", "deploy")

server host, user: user, roles: %w[app db web], ssh_options: { port: ENV.fetch("DEPLOY_PORT", 22).to_i, forward_agent: true }
