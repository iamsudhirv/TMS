require "rails_helper"

RSpec.describe "Pricing page", type: :request do
  it "is public and lists every plan with a billing switch, comparison table and FAQ" do
    get pricing_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("<title>Pricing · Tasku</title>")

    html = Nokogiri::HTML(response.body)
    expect(html.css(".plan-card h2").map(&:text)).to eq(%w[Free Pro Business Enterprise])
    expect(html.css(".plan-card.featured .plan-badge").text).to eq("Most popular")
    expect(html.css("[data-controller=billing-toggle] [data-period=monthly]")).not_to be_empty
    expect(html.css(".compare-table tbody tr").size).to be > 20
    expect(html.css(".accordion-item").size).to eq(PricingHelper::PRICING_FAQ.size)
  end

  it "shows yearly prices first and keeps the monthly ones hidden until the switch is used" do
    get pricing_path
    pro = Nokogiri::HTML(response.body).css(".plan-card.featured [data-billing-toggle-target=price]")
    yearly, monthly = pro.partition { |node| node["data-period"] == "yearly" }.map(&:first)
    expect(yearly.text).to include("$8", "billed yearly")
    expect(monthly.text).to include("$10", "billed monthly")
    expect(yearly["hidden"]).to be_nil
    expect(monthly["hidden"]).not_to be_nil
  end

  it "sends people to registration, and Enterprise to the sales email when one is configured" do
    get pricing_path
    html = Nokogiri::HTML(response.body)
    expect(html.css(".plan-card .plan-cta").map { |a| a["href"] }).to all(eq(new_registration_path))

    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("SALES_EMAIL").and_return("sales@example.test")
    get pricing_path
    enterprise = Nokogiri::HTML(response.body).css(".plan-card .plan-cta").last
    expect(enterprise["href"]).to start_with("mailto:sales@example.test")
  end

  it "has no inline styles or event handlers, and is linked from the home page" do
    get pricing_path
    body = response.body.gsub(/<svg.*?<\/svg>/m, "")
    expect(body).not_to match(/\sstyle="/)
    expect(body).not_to match(/\son(click|submit|change|load|input)=/i)
    get root_path
    expect(response.body).to include(%(href="#{pricing_path}"))
    expect(response.body).to include(%(href="/#features"))
  end
end
