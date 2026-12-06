require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  it "ships every icon referenced from views and helpers" do
    sources = Dir[Rails.root.join("app/{views,helpers}/**/*.{erb,rb}")]
    names = sources.flat_map { |f| File.read(f).scan(/\bicon\(?\s*"([a-z0-9-]+)"/).flatten }.uniq
    missing = names.reject { |n| Rails.root.join("app/assets/icons/#{n}.svg").exist? }
    expect(missing).to be_empty, "missing icons: #{missing.join(', ')}"
  end

  it "rejects unsafe icon names" do
    expect { helper.icon("../../config/master.key") }.to raise_error(ArgumentError)
  end
end
