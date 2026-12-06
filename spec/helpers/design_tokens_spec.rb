require "rails_helper"

# The whole app uses one corner radius (0.35rem). Only true circles (50%) are allowed to differ.
RSpec.describe "Design tokens" do
  let(:sources) { Rails.root.glob("app/assets/stylesheets/**/*.scss").reject { |f| f.basename.to_s == "variables.scss" || f.to_s.include?("/vendor/") } }

  it "uses the shared radius for every custom border-radius" do
    offenders = sources.flat_map do |file|
      file.read.scan(/border-(?:(?:top|bottom)-(?:left|right)-)?radius:\s*([^;}]+?)\s*(?:!important)?\s*[;}]/).flatten.reject do |value|
        value.start_with?("var(--radius)", "50%", "0")
      end.map { |v| "#{file.basename}: #{v}" }
    end
    expect(offenders).to be_empty
  end

  it "sets Bootstrap's radius variables to the same value" do
    variables = Rails.root.join("app/assets/stylesheets/variables.scss").read
    expect(variables).to include("$radius: 0.35rem;", "$border-radius: $radius;", "$border-radius-pill: $radius;", "$card-border-radius: $radius;")
    css = Rails.root.join("app/assets/builds/application.css").read
    expect(css).to include("--radius: 0.35rem", "--bs-border-radius: 0.35rem")
  end

  it "draws gantt bars with a matching corner" do
    expect(Rails.root.join("app/views/gantts/show.html.erb").read).to include('rx="5"')
  end
end
