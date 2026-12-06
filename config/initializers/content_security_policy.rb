# Strict CSP: only our own scripts/styles (nonce'd for importmap and Turbo's progress bar), no inline
# event handlers or style attributes. Set CSP_REPORT_ONLY=1 to log violations instead of blocking.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.font_src    :self, :data, "https://fonts.gstatic.com"
    policy.img_src     :self, :data, :blob
    policy.object_src  :none
    policy.script_src  :self
    policy.style_src   :self, "https://fonts.googleapis.com"
    policy.connect_src :self, :wss, :ws
    policy.frame_ancestors :none
    policy.base_uri    :self
    policy.form_action :self
  end

  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src style-src]
  config.content_security_policy_report_only = ENV["CSP_REPORT_ONLY"] == "1"
end
