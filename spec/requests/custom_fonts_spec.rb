require "rails_helper"

RSpec.describe "Add Google Fonts (Fonts page)", type: :request do
  KNOWN_FONTS = [ "Poppins", "Roboto Slab", "Pacifico", "Open Sans" ].freeze

  # A fake Google Fonts: knows KNOWN_FONTS; "Pacifico" only works without a weight axis (single-weight display font).
  let(:fetched) { [] }
  let(:fetcher) do
    lambda do |url|
      fetched << url
      family = url[/family=([^:&]+)/, 1].to_s.tr("+", " ")
      next nil unless KNOWN_FONTS.include?(family)
      next nil if family == "Pacifico" && url.include?(":wght")

      "@font-face {\n  font-family: '#{family}';\n  src: url(https://fonts.gstatic.com/x.woff2) format('woff2');\n}"
    end
  end

  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }

  let(:catalog) do
    [ { name: "Poppins", category: "Sans Serif", popularity: 4 }, { name: "Pop Culture", category: "Display", popularity: 900 },
      { name: "Super Poppy", category: "Handwriting", popularity: 300 }, { name: "Droppop", category: "Display", popularity: 100 },
      { name: "Roboto Slab", category: "Serif", popularity: 20 }, { name: "Open Sans", category: "Sans Serif", popularity: 2 },
      { name: "Pacifico", category: "Handwriting", popularity: 50 }, { name: "Outfit", category: "Sans Serif", popularity: 10 } ]
  end

  before do
    Fonts::GoogleCatalog.fetcher = fetcher
    Fonts::GoogleCatalog.catalog_fetcher = -> { catalog }
    sign_in admin
  end

  after do
    Fonts::GoogleCatalog.fetcher = nil
    Fonts::GoogleCatalog.reset_catalog!
  end

  def custom_names = in_tenant(org) { CustomFont.ordered.map(&:name) }

  describe Fonts::GoogleCatalog do
    it "accepts a font Google serves with a variable weight axis" do
      result = described_class.verify("Roboto Slab")
      expect(result).to have_attributes(ok: true, name: "Roboto Slab", google_family: "Roboto+Slab:wght@400..700")
    end

    it "falls back to a plain family for single-weight fonts" do
      expect(described_class.verify("Pacifico")).to have_attributes(ok: true, google_family: "Pacifico")
      expect(fetched.size).to eq(3)
    end

    it "rejects unknown fonts and unsafe names without touching the network" do
      expect(described_class.verify("Totally Fake Font")).to have_attributes(ok: false)
      expect(described_class.verify("Totally Fake Font").error).to include("wasn't found")
      fetched.clear
      [ "", "a", "Poppins;}body{display:none", "Pop\"pins", "../../etc/passwd", "<script>", "x" * 80 ].each do |bad|
        expect(described_class.verify(bad).ok).to be(false), "expected #{bad.inspect} to be rejected"
      end
      expect(fetched).to be_empty
    end

    it "reports a friendly message when Google can't be reached" do
      Fonts::GoogleCatalog.fetcher = ->(_url) { raise SocketError, "down" }
      expect(described_class.verify("Poppins").error).to include("Couldn't reach Google Fonts")
    end
  end

  describe "searching Google's catalog" do
    it "ranks exact, then prefix, then word-start, then substring matches, popular first" do
      names = Fonts::GoogleCatalog.search("pop").map { |f| f[:name] }
      expect(names).to eq([ "Poppins", "Pop Culture", "Super Poppy", "Droppop" ])
      expect(Fonts::GoogleCatalog.search("POPPINS").map { |f| f[:name] }).to eq([ "Poppins" ])
      expect(Fonts::GoogleCatalog.search("slab").map { |f| f[:name] }).to eq([ "Roboto Slab" ])
    end

    it "needs two characters, respects the limit and returns nothing for gibberish" do
      expect(Fonts::GoogleCatalog.search("p")).to eq([])
      expect(Fonts::GoogleCatalog.search("zzzz")).to eq([])
      expect(Fonts::GoogleCatalog.search("o", limit: 1)).to eq([])
      expect(Fonts::GoogleCatalog.search("op", limit: 2).size).to eq(2)
    end

    it "loads the catalog once and reuses it" do
      calls = 0
      Fonts::GoogleCatalog.catalog_fetcher = -> { calls += 1; catalog }
      Fonts::GoogleCatalog.reset_catalog!
      Fonts::GoogleCatalog.catalog_fetcher = -> { calls += 1; catalog }
      3.times { Fonts::GoogleCatalog.search("pop") }
      expect(calls).to eq(1)
    end

    it "serves JSON results for the autocomplete, flagging fonts already available" do
      post custom_fonts_path, params: { custom_font: { name: "Roboto Slab" } }
      get search_fonts_path(q: "o")
      expect(JSON.parse(response.body)["results"]).to eq([])
      get search_fonts_path(q: "robo")
      results = JSON.parse(response.body)["results"]
      expect(results).to eq([ { "name" => "Roboto Slab", "category" => "Serif", "added" => true } ])
      get search_fonts_path(q: "out")
      expect(JSON.parse(response.body)["results"]).to eq([ { "name" => "Outfit", "category" => "Sans Serif", "added" => true } ]) # built in
      get search_fonts_path(q: "pop")
      expect(JSON.parse(response.body)["results"].first).to eq({ "name" => "Poppins", "category" => "Sans Serif", "added" => false })
    end

    it "says so when the catalog can't be loaded and falls back to checking the typed name" do
      Fonts::GoogleCatalog.reset_catalog!
      Fonts::GoogleCatalog.catalog_fetcher = -> { raise SocketError, "offline" }
      get search_fonts_path(q: "pop")
      body = JSON.parse(response.body)
      expect(body["results"]).to eq([])
      expect(body["error"]).to include("unavailable")
      post custom_fonts_path, params: { custom_font: { name: "Poppins" } }
      expect(custom_names).to eq([ "Poppins" ]) # verification still works via the CSS probe
    end

    it "stores Google's own capitalisation of the name" do
      post custom_fonts_path, params: { custom_font: { name: "roboto  SLAB" } }
      expect(custom_names).to eq([ "Roboto Slab" ])
    end

    it "keeps the search for people who manage fonts" do
      dev = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: dev, role: Role.system("team_member")) }
      sign_out admin
      sign_in dev
      get search_fonts_path(q: "pop")
      expect(response).to have_http_status(:forbidden)
      sign_out dev
      get search_fonts_path(q: "pop")
      expect(response).to have_http_status(:found).or have_http_status(:unauthorized)
    end
  end

  describe CustomFont do
    it "validates names, builds a key and keeps fonts per organization" do
      in_tenant(org) do
        font = CustomFont.create!(name: "  Roboto   Slab ", google_family: "Roboto+Slab:wght@400..700")
        expect(font).to have_attributes(name: "Roboto Slab", key: "custom_roboto_slab")
        expect(CustomFont.new(name: "Roboto Slab", google_family: "Roboto+Slab")).not_to be_valid
        expect(CustomFont.new(name: "Outfit", google_family: "Outfit")).not_to be_valid # already built in
        expect(CustomFont.new(name: "Bad;Name", google_family: "Bad")).not_to be_valid
        expect(CustomFont.new(name: "Poppins", google_family: "Poppins;evil")).not_to be_valid
      end
      other = create(:organization)
      in_tenant(other) { expect(CustomFont.create!(name: "Roboto Slab", google_family: "Roboto+Slab")).to be_persisted }
    end

    it "limits how many fonts an organization can add" do
      in_tenant(org) do
        CustomFont::MAX_PER_ORGANIZATION.times { |i| CustomFont.create!(name: "Font #{i}", google_family: "Font+#{i}") }
        expect(CustomFont.new(name: "One More", google_family: "One+More")).not_to be_valid
      end
    end
  end

  describe "the Fonts page" do
    it "lists built-in fonts, the default and the add form with suggestions" do
      get custom_fonts_path
      expect(response.body).to include("Add a Google font", "Built-in", "Default", "Make default", "Popular fonts", 'data-controller="font-preview"')
      UiFont::BUILT_IN.each { |f| expect(response.body).to include(f.name) }
      expect(response.body).to include("family=#{UiFont.find(UiFont::DEFAULT).google_family}")
      expect(response.body).to include("Fonts") # sidebar entry
    end

    it "adds a verified font, shows it as Custom and offers it in Preferences" do
      post custom_fonts_path, params: { custom_font: { name: "Poppins" } }
      expect(response).to redirect_to(custom_fonts_path)
      expect(custom_names).to eq([ "Poppins" ])
      get custom_fonts_path
      expect(response.body).to include("Poppins", "Custom", "Remove")
      get edit_preferences_path
      expect(response.body).to include("Poppins", 'data-font="custom_poppins"', "family=Poppins:wght@400..700")
    end

    it "refuses fonts Google doesn't have, duplicates and nasty names" do
      post custom_fonts_path, params: { custom_font: { name: "Nope Sans" } }
      expect(flash[:alert]).to include("wasn't found")
      post custom_fonts_path, params: { custom_font: { name: "Poppins" } }
      post custom_fonts_path, params: { custom_font: { name: "Poppins" } }
      expect(flash[:alert]).to be_present
      post custom_fonts_path, params: { custom_font: { name: "Outfit" } }
      expect(flash[:alert]).to be_present
      post custom_fonts_path, params: { custom_font: { name: "x}</style><script>alert(1)</script>" } }
      expect(flash[:alert]).to be_present
      expect(custom_names).to eq([ "Poppins" ])
    end

    it "is only for people who manage organization settings" do
      dev = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: dev, role: Role.system("team_member")) }
      sign_out admin
      sign_in dev
      get custom_fonts_path
      expect(response).to have_http_status(:forbidden)
      post custom_fonts_path, params: { custom_font: { name: "Poppins" } }
      expect(response).to have_http_status(:forbidden)
      patch default_font_path, params: { key: "outfit" }
      expect(response).to have_http_status(:forbidden)
      expect(custom_names).to be_empty
    end
  end

  describe "organization default font and people's choices" do
    before { post custom_fonts_path, params: { custom_font: { name: "Poppins" } } }

    it "applies a custom default to everyone who hasn't chosen their own" do
      patch default_font_path, params: { key: "custom_poppins" }
      expect(org.reload.settings["default_font"]).to eq("custom_poppins")
      get projects_path
      expect(response.body).to include('data-font="custom_poppins"', "family=Poppins:wght@400..700", "/fonts/stylesheet?v=")

      patch preferences_path, params: { preferences: { font_family: "outfit" } } # a personal choice wins
      get projects_path
      expect(response.body).to include('data-font="outfit"')
    end

    it "lets people choose the custom font and rejects other organizations' fonts" do
      patch preferences_path, params: { preferences: { font_family: "custom_poppins" } }
      expect(admin.reload.preference("font_family")).to eq("custom_poppins")
      other_org, other_user = create_org_with("org_admin")
      sign_out admin
      sign_in other_user
      patch preferences_path, params: { preferences: { font_family: "custom_poppins" } }
      expect(other_user.reload.preference("font_family")).to eq(UiFont::DEFAULT)
      get custom_fonts_path
      expect(response.body).not_to include('data-font="custom_poppins"') # no row for another organization's font
      expect(response.body).not_to include("Remove")
      expect(other_org).to be_present
    end

    it "falls back gracefully when the font is removed" do
      patch default_font_path, params: { key: "custom_poppins" }
      patch preferences_path, params: { preferences: { font_family: "custom_poppins" } }
      font = in_tenant(org) { CustomFont.find_by!(name: "Poppins") }
      delete custom_font_path(font)
      expect(org.reload.settings["default_font"]).to be_nil
      get projects_path
      expect(response.body).to include(%(data-font="#{UiFont::DEFAULT}"))
      expect(response.body).not_to include("/fonts/stylesheet")
    end

    it "resets the default and rejects unknown keys" do
      patch default_font_path, params: { key: "custom_poppins" }
      patch default_font_path, params: { key: "" }
      expect(org.reload.settings["default_font"]).to be_nil
      patch default_font_path, params: { key: "comic_sans" }
      expect(flash[:alert]).to include("isn't available")
    end

    it "serves generated CSS only for the organization's own fonts" do
      get font_stylesheet_path(format: :css)
      expect(response.media_type).to eq("text/css")
      expect(response.body).to include('html[data-font="custom_poppins"] { --app-font: "Poppins"', '.font-option[data-font="custom_poppins"]')
      _o, other_user = create_org_with("org_admin")
      sign_out admin
      sign_in other_user
      get font_stylesheet_path(format: :css)
      expect(response.body).to eq("")
    end
  end

  it "adds no extra stylesheet request for organizations without custom fonts" do
    get projects_path
    expect(response.body).not_to include("/fonts/stylesheet")
  end
end
