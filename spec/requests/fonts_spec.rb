require "rails_helper"

RSpec.describe "Font families", type: :request do
  describe UiFont do
    it "offers the chosen font families, with a valid default and tidy lower-case keys" do
      expect(UiFont::OPTIONS.map(&:name)).to include("Instrument Sans", "Outfit", "Plus Jakarta Sans", "Montserrat", "Rubik", "Manrope", "Inter", "Google Sans Flex")
      expect(UiFont::KEYS).to all(match(/\A[a-z0-9_]+\z/))
      expect(UiFont::KEYS).to include(UiFont::DEFAULT)
    end

    it "falls back to the default for unknown values and builds a Google Fonts URL" do
      expect(UiFont.key_for("comic_sans")).to eq(UiFont::DEFAULT)
      expect(UiFont.key_for(nil)).to eq(UiFont::DEFAULT)
      expect(UiFont.stylesheet_url([ "rubik" ])).to eq("https://fonts.googleapis.com/css2?family=Rubik:wght@400..700&display=swap")
      expect(UiFont.stylesheet_url).to include("family=Outfit", "family=Plus+Jakarta+Sans", "family=Montserrat", "family=Manrope")
    end

    it "has a CSS rule for every font (SCSS list is in sync with the Ruby list)" do
      css = Rails.root.join("app/assets/builds/application.css").read
      UiFont::OPTIONS.each do |font|
        expect(css).to include("html[data-font=#{font.key}]"), "missing CSS for #{font.key}"
        expect(css).to include(font.name)
      end
    end
  end

  describe "choosing a font" do
    let!(:org_and_user) { create_org_with("team_member") }
    let(:user) { org_and_user.last }

    before { sign_in user }

    it "defaults to the app default font and loads only that font" do
      get projects_path
      default = UiFont.find(UiFont::DEFAULT)
      expect(response.body).to include(%(data-font="#{default.key}"), "family=#{default.google_family}")
      other = UiFont::OPTIONS.find { |f| f.key != default.key }
      expect(response.body).not_to include("family=#{other.google_family}")
    end

    it "saves the choice per user, applies it and loads only the chosen family" do
      get edit_preferences_path
      expect(response.body).to include("Font family", "Outfit", "Plus Jakarta Sans", "Montserrat", "Rubik", "Manrope", "font-sample")
      expect(response.body).to include("family=Manrope") # previews need every font on this page

      patch preferences_path, params: { preferences: { font_family: "manrope" } }
      expect(user.reload.preference("font_family")).to eq("manrope")
      get projects_path
      expect(response.body).to include('data-font="manrope"', "family=Manrope")
      expect(response.body).not_to include("family=#{UiFont.find(UiFont::DEFAULT).google_family}")
    end

    it "ignores unknown font names and keeps notification settings" do
      patch preferences_path, params: { preferences: { font_family: "<script>", email_comments: "1" } }
      expect(user.reload.preference("font_family")).to eq(UiFont::DEFAULT)
      expect(user.preference("email_comments")).to be(true)
    end

    it "does not leak one person's font to another" do
      patch preferences_path, params: { preferences: { font_family: "rubik" } }
      other_user = create(:user)
      in_tenant(org_and_user.first) { create(:membership, organization: org_and_user.first, user: other_user, role: Role.system("team_member")) }
      sign_out user
      sign_in other_user
      get projects_path
      expect(response.body).to include(%(data-font="#{UiFont::DEFAULT}"))
    end
  end

  it "uses the default font on public pages" do
    get root_path
    expect(response.body).to include(%(data-font="#{UiFont::DEFAULT}"))
    get new_user_session_path
    expect(response.body).to include(%(data-font="#{UiFont::DEFAULT}"))
  end
end
