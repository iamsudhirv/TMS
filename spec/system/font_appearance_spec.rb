require "rails_helper"

RSpec.describe "Text size and weight in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:user) { org_and_user.last }

  before { sign_in user }

  it "previews the choice live, and applies it to the whole app on save" do
    visit custom_fonts_path
    base = page.evaluate_script("parseFloat(getComputedStyle(document.documentElement).fontSize)")
    select "Extra large (125%)", from: "appearance_size"
    select "Semibold (600)", from: "appearance_weight"
    expect(page).to have_css(".type-preview[data-size='xlarge'][data-weight='semibold']")
    expect(page.evaluate_script("getComputedStyle(document.querySelector('.type-preview')).fontWeight")).to eq("600")
    expect(page.evaluate_script("parseFloat(getComputedStyle(document.documentElement).fontSize)")).to eq(base) # not applied before saving

    click_button "Save size & weight"
    expect(page).to have_text("Text size and weight saved")
    expect(page.evaluate_script("parseFloat(getComputedStyle(document.documentElement).fontSize)")).to eq(base * 1.25)
    expect(page.evaluate_script("getComputedStyle(document.body).fontWeight")).to eq("600")
    errors = browser_errors.reject { |m| m.include?("favicon") || m.include?("fonts.g") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end
end
