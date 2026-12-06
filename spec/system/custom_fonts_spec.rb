require "rails_helper"

RSpec.describe "Fonts page in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:user) { org_and_user.last }

  let(:catalog) do
    [ { name: "Poppins", category: "Sans Serif", popularity: 4 }, { name: "Pop Culture", category: "Display", popularity: 900 },
      { name: "Lato", category: "Sans Serif", popularity: 5 }, { name: "Roboto", category: "Sans Serif", popularity: 1 } ]
  end

  before do
    Fonts::GoogleCatalog.catalog_fetcher = -> { catalog }
    sign_in user
  end

  after { Fonts::GoogleCatalog.reset_catalog! }

  it "searches as you type, picks with the keyboard, previews only real fonts and fills the box from suggestions" do
    visit custom_fonts_path
    input = find("#custom_font_name")
    input.send_keys("pop")
    expect(page).to have_css(".font-result", count: 2, wait: 5)
    expect(page).to have_css(".font-result", text: "Poppins")
    expect(page).to have_no_css("link[href*='fonts.googleapis.com/css2?family=Pop']", visible: :all) # partial names never hit Google
    expect(page).to have_css("[data-font-preview-target=status]", text: "Pick a font from the list")

    input.send_keys(:down, :down, :enter) # second result: Pop Culture
    expect(input.value).to eq("Pop Culture")
    expect(page).to have_css("link[href*='family=Pop+Culture']", visible: :all, wait: 5)
    expect(page).to have_no_css(".font-result")
    expect(page.evaluate_script("document.querySelector('[data-font-preview-target=sample]').style.fontFamily")).to include("Pop Culture")

    input.fill_in with: "Poppins" # an exact name previews straight away
    expect(page).to have_css("link[href*='family=Poppins']", visible: :all, wait: 5)

    find(".suggestion", text: "Lato").click
    expect(input.value).to eq("Lato")
    expect(page).to have_css("link[href*='family=Lato']", visible: :all, wait: 5)

    input.fill_in with: "bad;name"
    expect(page).to have_css("[data-font-preview-target=status]", text: "letters, numbers and spaces", wait: 5)
    input.fill_in with: "zzzzz"
    expect(page).to have_css("[data-font-preview-target=status]", text: "No Google font matches", wait: 5)
    page.save_screenshot("/tmp/shots/fonts_page.png") if ENV["SCREENSHOTS"]
    errors = browser_errors.reject { |m| m.include?("favicon") || m.include?("fonts.googleapis.com") || m.include?("fonts.gstatic.com") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "shows a friendly message when the font catalog can't be loaded" do
    Fonts::GoogleCatalog.reset_catalog!
    Fonts::GoogleCatalog.catalog_fetcher = -> { raise SocketError, "offline" }
    visit custom_fonts_path
    find("#custom_font_name").send_keys("pop")
    expect(page).to have_css("[data-font-preview-target=status]", text: "Font search is unavailable", wait: 5)
  end
end
