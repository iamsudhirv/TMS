require "rails_helper"

RSpec.describe "Task settings in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }

  before do
    in_tenant(org) { TaskStatus.ensure_defaults! }
    sign_in user
  end

  def order = in_tenant(org) { TaskStatus.ordered.pluck(:name) }

  it "reorders statuses with the buttons and keeps the order after a reload" do
    visit task_options_path
    page.save_screenshot("/tmp/shots/task_settings_statuses.png") if ENV["SCREENSHOTS"]
    row = find("[data-sortable-target=item]", text: "To Do")
    row.find("button[aria-label='Move To Do down']").click
    expect(page).to have_css("[data-sortable-status]", text: "Order saved", wait: 5)
    expect(order.first(2)).to eq([ "In Progress", "To Do" ])
    visit task_options_path
    expect(all("[data-sortable-target=item] .chip").map(&:text).first(2)).to eq([ "In Progress", "To Do" ])
  end

  it "edits a status in place and previews a new label live" do
    visit task_options_path
    row = find("[data-sortable-target=item]", text: "Blocked")
    row.click_button("Edit")
    expect(row).to have_css("form.option-edit", visible: :visible)
    row.fill_in "task_option[name]", with: "On hold"
    row.click_button("Save")
    expect(page).to have_text("Saved “On hold”")
    expect(order).to include("On hold")

    click_button "Labels"
    pane = find("#pane-labels")
    pane.fill_in "task_option[name]", with: "frontend"
    pane.find(".swatch-rose").click
    expect(pane).to have_css("[data-swatch-preview-target=chip].chip-rose", text: "frontend")
    pane.click_button("Add label")
    expect(page).to have_css("#pane-labels.active .chip-rose", text: "frontend", wait: 5)
    page.save_screenshot("/tmp/shots/task_settings.png") if ENV["SCREENSHOTS"]
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end
end
