class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAILER_FROM", "Tasku <no-reply@tasku.local>")
  layout "mailer"
end
