require "rails_helper"

RSpec.describe "Text size and weight", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }

  def html_attrs = response.body[/<html[^>]*>/]

  before { sign_in admin }

  it "defaults to the standard size and weight" do
    get dashboard_path
    expect(html_attrs).to include('data-size="default"', 'data-weight="regular"')
  end

  it "saves the organization default from the Fonts page and applies it on the next page" do
    get custom_fonts_path
    doc = Nokogiri::HTML(response.body)
    expect(doc.css("select[name='appearance[size]'] option").map { |o| o["value"] }).to eq(UiFont::SIZES.keys)
    expect(doc.css("select[name='appearance[weight]'] option").map { |o| o["value"] }).to eq(UiFont::WEIGHTS.keys)
    expect(doc.at_css("[data-controller='type-preview'] .type-preview")).to be_present

    patch font_appearance_path, params: { appearance: { size: "large", weight: "medium" } }
    expect(response).to redirect_to(custom_fonts_path)
    expect(org.reload.settings).to include("default_font_size" => "large", "default_font_weight" => "medium")
    get dashboard_path
    expect(html_attrs).to include('data-size="large"', 'data-weight="medium"')
    get custom_fonts_path
    expect(response.body).to include('data-size="large"')
  end

  it "rejects values that aren't in the lists" do
    patch font_appearance_path, params: { appearance: { size: "gigantic", weight: "medium" } }
    expect(flash[:alert]).to be_present
    expect(org.reload.settings).not_to include("default_font_size")
    patch font_appearance_path, params: { appearance: { size: "large", weight: "<script>" } }
    expect(org.reload.settings).not_to include("default_font_weight")
  end

  it "lets a person override the organization default in Preferences, and go back to it" do
    patch font_appearance_path, params: { appearance: { size: "small", weight: "regular" } }
    patch preferences_path, params: { preferences: { font_size: "xlarge", font_weight: "semibold", font_family: "outfit" } }
    expect(admin.reload.preference("font_size")).to eq("xlarge")
    get dashboard_path
    expect(html_attrs).to include('data-size="xlarge"', 'data-weight="semibold"')

    patch preferences_path, params: { preferences: { font_size: "", font_weight: "", font_family: "outfit" } }
    get dashboard_path
    expect(html_attrs).to include('data-size="small"', 'data-weight="regular"')
    get edit_preferences_path
    expect(response.body).to include("Organization default (Small")
  end

  it "keeps non-admins away from the organization setting" do
    member = create(:user)
    in_tenant(org) { create(:membership, organization: org, user: member, role: Role.system("team_member")) }
    sign_out admin
    sign_in member
    patch font_appearance_path, params: { appearance: { size: "large", weight: "medium" } }
    expect(response).to have_http_status(:forbidden)
    expect(org.reload.settings).not_to include("default_font_size")
  end

  it "ships CSS for every size and weight, without inline styles" do
    sheet = Rails.root.join("app/assets/builds/application.css").read
    UiFont::SIZES.each_key { |k| expect(sheet).to include(%(html[data-size=#{k}])).or include(%(html[data-size="#{k}"])) }
    UiFont::WEIGHTS.each_key { |k| expect(sheet).to match(/html\[data-weight="?#{k}"?\] body/) }
    get custom_fonts_path
    expect(response.body).not_to match(/\sstyle=/)
  end
end
