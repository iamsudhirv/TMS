# Rate limiting for sensitive endpoints.
class Rack::Attack
  Rack::Attack.cache.store = Rails.cache unless Rails.env.test?

  throttle("logins/ip", limit: 20, period: 1.minute) { |req| req.ip if req.post? && req.path == "/users/sign_in" }
  throttle("logins/email", limit: 8, period: 1.minute) do |req|
    req.params.dig("user", "email").to_s.downcase.presence if req.post? && req.path == "/users/sign_in"
  end
  throttle("password_resets/ip", limit: 5, period: 5.minutes) { |req| req.ip if req.post? && req.path == "/users/password" }
  throttle("registrations/ip", limit: 10, period: 1.hour) { |req| req.ip if req.post? && req.path == "/register" }
  throttle("invitation_accept/ip", limit: 20, period: 5.minutes) { |req| req.ip if req.path.start_with?("/invitations/accept/") }

  # Blanket limits so a single client can't hammer the app or the expensive endpoints.
  throttle("requests/ip", limit: 600, period: 1.minute) { |req| req.ip unless req.path.start_with?("/assets", "/up") }
  throttle("search/ip", limit: 40, period: 1.minute) { |req| req.ip if req.path == "/search" }
  throttle("uploads/ip", limit: 40, period: 5.minutes) { |req| req.ip if req.post? && req.path.match?(%r{\A/tasks/\d+/attachments\z}) }
  throttle("exports/ip", limit: 20, period: 5.minutes) { |req| req.ip if req.path.end_with?(".csv") }

  self.throttled_responder = lambda do |_request|
    [ 429, { "content-type" => "text/plain", "retry-after" => "60" }, [ "Too many requests. Please try again shortly.\n" ] ]
  end
end
