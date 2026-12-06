require "rails_helper"

RSpec.describe "Comment editor in a real browser", type: :system, js: true do
  let!(:org_and_user) { create_org_with("org_admin") }
  let(:org) { org_and_user.first }
  let(:user) { org_and_user.last }
  let!(:task) do
    project = in_tenant(org) { create(:project, organization: org, project_manager: user, code: "APO") }
    in_tenant(org) { create(:task, organization: org, project: project, title: "Editor demo") }
  end

  before { sign_in user }

  # Ctrl+A moves the cursor on macOS, so select through the DOM.
  def select_all(field) = page.execute_script("arguments[0].focus(); arguments[0].select()", field)

  it "formats text from the toolbar, previews it and posts it" do
    visit task_path(task)
    editor = find("#comment_body").ancestor('[data-controller="editor"]')
    textarea = find("#comment_body")
    textarea.click
    textarea.send_keys("Hello world")
    select_all(textarea)
    editor.find('button[aria-label="Bold"]').click
    expect(textarea.value).to eq("**Hello world**")

    editor.find('button[aria-label="Bulleted list"]').click
    expect(textarea.value).to start_with("- ")

    editor.find(".ed-tab", text: "Preview").click
    expect(editor).to have_css(".editor-preview strong", text: "Hello world", wait: 5)
    expect(editor).to have_css('[data-editor-target="write"][hidden]', visible: :all)

    editor.find(".ed-tab", text: "Write").click
    expect(editor).to have_css("textarea#comment_body")
    page.save_screenshot("/tmp/shots/editor.png") if ENV["SCREENSHOTS"]
    editor.find("button.send-btn").click
    expect(page).to have_css("#comments .markdown strong", text: "Hello world", wait: 8)
    errors = browser_errors.reject { |m| m.include?("favicon") }
    expect(errors).to be_empty, "browser console errors:\n#{errors.join("\n")}"
  end

  it "supports keyboard shortcuts and the link button" do
    visit task_path(task)
    textarea = find("#comment_body")
    textarea.click
    textarea.send_keys("word")
    select_all(textarea)
    textarea.send_keys([ :control, "i" ])
    expect(textarea.value).to eq("_word_")
    find('button[aria-label="Link"]', match: :first).click
    expect(textarea.value).to include("](https://)")
  end
end
