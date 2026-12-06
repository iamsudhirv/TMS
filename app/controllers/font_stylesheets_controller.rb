# CSS variables for the organization's custom fonts, served from our own origin (the CSP forbids inline styles).
class FontStylesheetsController < ApplicationController
  def show
    skip_authorization
    css = UiFont.custom_options(current_organization).map do |font|
      stack = %("#{font.name}", #{UiFont::FALLBACK})
      %(html[data-font="#{font.key}"] { --app-font: #{stack}; }\n.font-option[data-font="#{font.key}"], .font-row[data-font="#{font.key}"] { font-family: #{stack}; }\n)
    end.join
    expires_in 5.minutes, public: false
    render plain: css, content_type: "text/css"
  end
end
