# The development inbox renders emails with inline styles, which the app's strict CSP would block.
if Rails.env.development?
  Rails.application.config.to_prepare do
    LetterOpenerWeb::ApplicationController.content_security_policy(false) if defined?(LetterOpenerWeb::ApplicationController)
  end
end
