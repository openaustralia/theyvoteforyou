# frozen_string_literal: true

Capybara.javascript_driver = :selenium_chrome_headless

# Replaces Capybara's own registration (capybara/registrations/drivers.rb), keeping its arguments.
Capybara.register_driver :selenium_chrome_headless do |app|
  args = %w[--headless=new --disable-site-isolation-trials]
  # In a Docker container (`make test`), Chrome's sandbox lacks the kernel features it needs and /dev/shm is too
  # small, so Chrome exits on start. Elsewhere, including CI, the sandbox stays on.
  args += %w[--no-sandbox --disable-dev-shm-usage] if File.exist?("/.dockerenv")
  options = Selenium::WebDriver::Chrome::Options.new(args:)
  # Selenium locks the port below this one while starting chromedriver, so checkouts running browser specs at the
  # same time need ports at least 2 apart. See "Port clashes" in docs/development.md.
  service = Selenium::WebDriver::Service.chrome(port: ENV.fetch("CHROMEDRIVER_PORT", 9515).to_i)
  Capybara::Selenium::Driver.new(app, browser: :chrome, options:, service:)
end
Capybara.server = :webrick

# Selenium talks to the browser over local HTTP, so these must not be blocked
WebMock.disable_net_connect!(allow_localhost: true)
VCR.configure { |c| c.ignore_localhost = true }

RSpec.configure do |config|
  # Selenium Manager only ships x86 Linux binaries and Google publishes no Linux ARM Chrome, so :js specs can't start
  # a browser on Linux ARM. macOS on Apple Silicon is fine, and so is the x86 CI job.
  config.filter_run_excluding js: true if RbConfig::CONFIG["host_cpu"].match?(/arm|aarch64/) && RbConfig::CONFIG["host_os"].match?(/linux/)

  config.include Warden::Test::Helpers, type: :feature

  config.after(type: :feature) do
    Warden.test_reset!
  end
end

# Chrome 158 rejects `Storage.clearDataForOrigin` with origin "*", which Capybara 3.40.0 calls at the end of every
# `reset!`, so each browser spec fails in teardown. Until a release includes the upstream fix, clear cookies and the
# local storage of each origin this tab visited instead. Guarded to 3.40.0 so it drops away on upgrade: delete this
# module when Capybara is upgraded. Tracked in https://github.com/openaustralia/theyvoteforyou/issues/1945
# Upstream fix, unreleased as at December 2026: https://github.com/teamcapybara/capybara/pull/2867
if Capybara::VERSION == "3.40.0"
  module ChromeWildcardOriginClear
    private

    # `visited_origins` also calls `execute_cdp`, which the guard clause passes through to Capybara unchanged.
    def execute_cdp(cmd, params = {})
      return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super("Network.clearBrowserCookies")
      # Capybara leaves local storage out of `storageTypes` when `clear_local_storage: false`
      return unless params[:storageTypes].to_s.include?("local_storage")

      visited_origins.each do |origin|
        super("Storage.clearDataForOrigin", origin:, storageTypes: "local_storage")
      end
    end

    def visited_origins
      execute_cdp("Page.getNavigationHistory")["entries"].filter_map { |entry| origin_of(entry["url"]) }.uniq
    end

    # Only http(s) pages have local storage worth clearing, not about:blank or Chrome's error pages
    def origin_of(url)
      uri = URI.parse(url)
      uri.origin if uri.is_a?(URI::HTTP)
    rescue URI::InvalidURIError
      nil
    end
  end

  Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeWildcardOriginClear)
end
