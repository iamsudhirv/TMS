# Admin screen to add Google Fonts for the organization and choose the organization-wide default font.
class CustomFontsController < ApplicationController
  def index
    authorize :font, :index?
    skip_policy_scope
    @built_in = UiFont::BUILT_IN
    @custom = CustomFont.ordered.to_a
    @default_key = UiFont.resolve(nil)
    @suggestions = %w[Poppins Roboto Open\ Sans Lato Nunito DM\ Sans Work\ Sans Source\ Sans\ 3 Space\ Grotesk Figtree Lexend Public\ Sans Sora Urbanist Be\ Vietnam\ Pro]
                         .reject { |n| (@built_in.map(&:name) + @custom.map(&:name)).any? { |existing| existing.casecmp?(n) } }
  end

  # GET /fonts/search?q=pop → matching Google fonts for the autocomplete (JSON).
  def search
    authorize :font, :index?
    taken = (UiFont.options.map(&:name)).map(&:downcase)
    results = Fonts::GoogleCatalog.search(params[:q]).map { |f| { name: f[:name], category: f[:category], added: taken.include?(f[:name].downcase) } }
    render json: { results: results }
  rescue Fonts::GoogleCatalog::Unavailable
    render json: { results: [], error: "Font search is unavailable right now. You can still type the exact font name and add it." }
  end

  def create
    authorize :font, :create?
    result = Fonts::GoogleCatalog.verify(params.dig(:custom_font, :name))
    return redirect_to(custom_fonts_path, alert: result.error) unless result.ok

    font = CustomFont.new(name: result.name, google_family: result.google_family, created_by: current_user)
    if font.save
      redirect_to custom_fonts_path, notice: "#{font.name} added. Everyone can now pick it under Preferences → Font family."
    else
      redirect_to custom_fonts_path, alert: font.errors.full_messages.to_sentence
    end
  end

  def destroy
    authorize :font, :destroy?
    font = CustomFont.find(params[:id])
    font.destroy!
    clear_default_if(font.key)
    redirect_to custom_fonts_path, notice: "#{font.name} removed. People who used it fall back to the default font."
  end

  # PATCH /fonts/default — key of any available font, or blank to go back to the app default.
  def default
    authorize :font, :default?
    key = params[:key].to_s
    return redirect_to(custom_fonts_path, alert: "That font isn't available.") unless key.blank? || UiFont.valid?(key)

    current_organization.update!(settings: current_organization.settings.to_h.merge("default_font" => key.presence))
    redirect_to custom_fonts_path, notice: key.blank? ? "Default font reset." : "#{UiFont.find(key).name} is now the default font for everyone who hasn't chosen their own."
  end

  # PATCH /fonts/appearance — the organization's default text size and weight (applies on save, to everyone who hasn't chosen their own).
  def appearance
    authorize :font, :default?
    size = params.dig(:appearance, :size).to_s
    weight = params.dig(:appearance, :weight).to_s
    unless UiFont::SIZES.key?(size) && UiFont::WEIGHTS.key?(weight)
      return redirect_to(custom_fonts_path, alert: "Choose a size and weight from the lists.")
    end

    current_organization.update!(settings: current_organization.settings.to_h.merge("default_font_size" => size, "default_font_weight" => weight))
    redirect_to custom_fonts_path, notice: "Text size and weight saved."
  end

  private

  def clear_default_if(key)
    return unless current_organization.settings.to_h["default_font"] == key

    current_organization.update!(settings: current_organization.settings.to_h.merge("default_font" => nil))
  end
end
