# The font families people can choose for the interface (Preferences → Appearance).
# Where fonts are managed:
#   * this class                         – the built-in choices, the default, and the lookup that adds an organization's custom fonts
#   * Fonts page (CustomFontsController) – admins add Google Fonts per organization (stored in custom_fonts) and pick an organization default
#   * app/views/layouts/_fonts.html.erb  – the Google Fonts <link> (only the chosen font; all of them on Preferences / Fonts pages)
#   * app/assets/stylesheets/variables.scss ($ui-fonts) + application.scss – CSS variable per built-in font, switched by <html data-font="…">
#   * /fonts/stylesheet.css              – generated CSS variables for the organization's custom fonts
#   * config/initializers/content_security_policy.rb – allows fonts.googleapis.com / fonts.gstatic.com
#   * users.preferences["font_family"]   – each person's choice; organizations.settings["default_font"] – the organization default
class UiFont
  Option = Struct.new(:key, :name, :google_family, keyword_init: true) do
    def css_family = %("#{name}")
  end

  BUILT_IN = [
    Option.new(key: "instrument_sans", name: "Instrument Sans", google_family: "Instrument+Sans:wght@400..700"),
    Option.new(key: "outfit", name: "Outfit", google_family: "Outfit:wght@400..700"),
    Option.new(key: "plus_jakarta_sans", name: "Plus Jakarta Sans", google_family: "Plus+Jakarta+Sans:wght@400..700"),
    Option.new(key: "montserrat", name: "Montserrat", google_family: "Montserrat:wght@400..700"),
    Option.new(key: "rubik", name: "Rubik", google_family: "Rubik:wght@400..700"),
    Option.new(key: "manrope", name: "Manrope", google_family: "Manrope:wght@400..700"),
    Option.new(key: "inter", name: "Inter", google_family: "Inter:wght@400..700"),
    Option.new(key: "google_sans_flex", name: "Google Sans Flex", google_family: "Google+Sans+Flex:wght@400..700")
  ].freeze

  OPTIONS = BUILT_IN # kept for older callers
  # Text size scales every rem-based measure (html font-size); weight is the base weight of body text (the fonts load 400–700).
  SIZES = { "small" => "Small (87%)", "default" => "Default (100%)", "large" => "Large (112%)", "xlarge" => "Extra large (125%)" }.freeze
  WEIGHTS = { "regular" => "Regular (400)", "medium" => "Medium (500)", "semibold" => "Semibold (600)" }.freeze
  DEFAULT_SIZE = "default".freeze
  DEFAULT_WEIGHT = "regular".freeze
  DEFAULT = "outfit".freeze
  KEYS = BUILT_IN.map(&:key).freeze
  FALLBACK = %(system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif).freeze

  class << self
    # Built-in fonts plus the organization's custom ones (memoised for the request).
    def options(org = Current.organization)
      return BUILT_IN + custom_options(org) unless org && org == Current.organization

      Current.font_options ||= BUILT_IN + custom_options(org)
    end

    def custom_options(org)
      return [] unless org

      Tenant.unscoped { CustomFont.where(organization_id: org.id).ordered.to_a }.map do |font|
        Option.new(key: font.key, name: font.name, google_family: font.google_family)
      end
    end

    def custom?(key, org = Current.organization) = custom_options(org).any? { |o| o.key == key.to_s }

    def valid?(key, org = Current.organization) = options(org).any? { |o| o.key == key.to_s }

    # Always returns a known key, falling back to the global default.
    def key_for(key, org = Current.organization) = valid?(key, org) ? key.to_s : DEFAULT

    # A person's saved choice, else the organization's default, else the global default.
    def resolve(preference, org = Current.organization)
      return preference.to_s if preference.present? && valid?(preference, org)

      org_default = org&.settings.to_h["default_font"]
      org_default.present? && valid?(org_default, org) ? org_default : DEFAULT
    end

    # Size / weight: a person's own choice, else the organization default, else the standard.
    def resolve_size(preference, org = Current.organization) = resolve_choice(preference, org, "default_font_size", SIZES, DEFAULT_SIZE)

    def resolve_weight(preference, org = Current.organization) = resolve_choice(preference, org, "default_font_weight", WEIGHTS, DEFAULT_WEIGHT)

    def find(key, org = Current.organization)
      wanted = key_for(key, org)
      options(org).find { |o| o.key == wanted }
    end

    def resolve_choice(preference, org, setting, allowed, fallback)
      return preference.to_s if allowed.key?(preference.to_s)

      org_default = org&.settings.to_h[setting].to_s
      allowed.key?(org_default) ? org_default : fallback
    end
    private :resolve_choice

    # One Google Fonts stylesheet URL for the given option keys (default: every available font).
    def stylesheet_url(keys = nil, org = Current.organization)
      keys ||= options(org).map(&:key)
      families = Array(keys).map { |k| find(k, org).google_family }.uniq.map { |f| "family=#{f}" }.join("&")
      "https://fonts.googleapis.com/css2?#{families}&display=swap"
    end
  end
end
