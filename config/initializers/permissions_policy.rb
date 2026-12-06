Rails.application.config.permissions_policy do |policy|
  policy.camera      :none
  policy.microphone  :none
  policy.geolocation :none
  policy.payment     :none
end

# Rails emits the legacy Feature-Policy header from the DSL above; also send the current standard header.
Rails.application.config.action_dispatch.default_headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=(), payment=()"
