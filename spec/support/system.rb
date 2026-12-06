# System specs drive the real HTML forms. By default they use rack_test (fast, no JavaScript); tag a spec with
# `js: true` to run it in headless Chrome, with browser console logging so CSP violations and script errors fail the spec.
Capybara.register_driver :headless_chrome_with_logs do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  %w[--headless=new --no-sandbox --disable-gpu --window-size=1400,1000 --hide-scrollbars].each { |arg| options.add_argument(arg) }
  options.add_option("goog:loggingPrefs", { browser: "ALL" })
  Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
end

# Capybara 3.40's session reset asks Chrome to clear storage for origin "*", which Chrome 158+ rejects
# ("* is not a valid URL"). Cookies are still cleared by the reset, so skipping that one CDP call is safe.
require "capybara/selenium/driver"
Capybara::Selenium::Driver::ChromeDriver.prepend(Module.new do
  def execute_cdp(command, **params)
    return if command == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super
  end
end)

RSpec.configure do |config|
  config.before(:each, type: :system) { driven_by(:rack_test) }
  config.before(:each, type: :system, js: true) { driven_by(:headless_chrome_with_logs) }
end

# Severe browser console messages (CSP violations, uncaught errors) since the page loaded.
def browser_errors
  page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
end
