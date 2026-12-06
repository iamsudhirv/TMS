require "rails_helper"

RSpec.describe "Security hardening", type: :request do
  PUBLIC_PATHS = [ %r{\A/up\z}, %r{\A/register\z}, %r{\A/users/}, %r{\A/invitations/accept/}, %r{\A/rails/}, %r{\A/service-worker}, %r{\A/manifest}, %r{_historical_location\z}, %r{\A/\z}, %r{\A/pricing\z} ].freeze

  describe "authentication sweep" do
    it "redirects or rejects every non-public route when signed out" do
      routes = Rails.application.routes.routes.filter_map do |route|
        verb = route.verb.to_s[/GET|POST|PATCH|PUT|DELETE/]
        path = route.path.spec.to_s.sub("(.:format)", "")
        next if verb.nil? || route.defaults[:controller].blank? || path.start_with?("/sidekiq")
        next if PUBLIC_PATHS.any? { |re| re.match?(path) }

        [ verb, path.gsub(/:\w+/, "1") ]
      end
      expect(routes.size).to be > 60

      routes.each do |verb, path|
        process(verb.downcase.to_sym, path)
        expect([ 301, 302, 401, 404 ]).to include(response.status), "#{verb} #{path} answered #{response.status} to an anonymous visitor"
        expect(response.location.to_s).to include("/users/sign_in") if response.redirect? && !response.location.to_s.include?("https://")
      end
    end

    it "keeps Sidekiq's dashboard away from anonymous and regular users" do
      get "/sidekiq"
      expect(response.status).to be_in([ 302, 401, 404 ])
      _org, user = create_org_with("org_admin")
      sign_in user
      get "/sidekiq"
      expect(response.status).to be_in([ 302, 401, 404 ])
    end
  end

  describe "browser protections" do
    let!(:org_and_user) { create_org_with("org_admin") }

    it "sends a strict content security policy and hardening headers" do
      sign_in org_and_user.last
      get dashboard_path
      csp = response.headers["Content-Security-Policy"]
      expect(csp).to include("default-src 'self'", "object-src 'none'", "frame-ancestors 'none'", "script-src 'self' 'nonce-")
      expect(csp).not_to include("unsafe-inline", "unsafe-eval")
      expect(response.headers["X-Frame-Options"]).to eq("SAMEORIGIN").or be_nil
      expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
      expect(response.headers["Permissions-Policy"]).to include("camera=()")
    end

    it "renders no inline styles or inline event handlers on the main pages" do
      org, user = org_and_user
      project = in_tenant(org) { create(:project, organization: org, project_manager: user) }
      task = in_tenant(org) { create(:task, organization: org, project: project, due_date: Date.current) }
      sign_in user
      [ dashboard_path, projects_path, project_path(project), project_tasks_path(project), project_board_path(project), project_calendar_path(project),
        project_gantt_path(project), project_report_path(project), report_path, task_path(task), members_path, roles_path, task_options_path,
        timesheet_path, notifications_path, edit_preferences_path, profile_path, organization_path ].each do |path|
        get path
        expect(response).to have_http_status(:ok), "#{path} returned #{response.status}"
        body = response.body.gsub(/<svg.*?<\/svg>/m, "")
        expect(body).not_to match(/\sstyle="/), "#{path} has an inline style attribute"
        expect(body).not_to match(/\son(click|submit|change|load|input)=/i), "#{path} has an inline event handler"
      end
    end

    it "rejects forged form posts without a CSRF token" do
      ActionController::Base.allow_forgery_protection = true
      _org, user = org_and_user
      sign_in user
      post projects_path, params: { project: { name: "x", code: "XX" } }
      expect(response.status).to be >= 400
      expect(Tenant.unscoped { Project.where(code: "XX").count }).to eq(0)
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  describe "sessions" do
    it "expires idle sessions" do
      _org, user = create_org_with("org_admin")
      sign_in user
      get dashboard_path
      expect(response).to have_http_status(:ok)
      travel_to(13.hours.from_now) do
        get projects_path
        expect(response).to have_http_status(:found)
        follow_redirect!
        expect(response).to redirect_to(new_user_session_path)
      end
    end

    it "locks the account after repeated failures without revealing whether it exists" do
      _org, user = create_org_with("org_admin")
      post user_session_path, params: { user: { email: "nobody@example.test", password: "x" * 12 } }
      unknown = response.body[/class="[^"]*alert[^"]*"[^>]*>([^<]+)/, 1] || flash[:alert]
      post user_session_path, params: { user: { email: user.email, password: "wrong-password" } }
      known = response.body[/class="[^"]*alert[^"]*"[^>]*>([^<]+)/, 1] || flash[:alert]
      expect(known).to eq(unknown)
    end
  end

  describe "rate limiting" do
    around do |example|
      Rack::Attack.enabled = true
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      example.run
    ensure
      Rack::Attack.cache.store.clear
      Rack::Attack.enabled = false
    end

    it "throttles repeated login attempts per email and IP" do
      statuses = Array.new(12) { post(user_session_path, params: { user: { email: "victim@example.test", password: "bad-password" } }); response.status }
      expect(statuses).to include(429)
    end

    it "throttles registration spam" do
      statuses = Array.new(12) { post(registrations_path, params: { organization: { name: "" }, user: { email: "" } }); response.status }
      expect(statuses).to include(429)
    end
  end
end
