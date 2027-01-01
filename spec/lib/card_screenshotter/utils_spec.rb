# frozen_string_literal: true

require "spec_helper"

describe CardScreenshotter::Utils do
  subject(:screenshotter) { described_class.new }

  let(:driver) { instance_double(Selenium::WebDriver::Driver) }

  before do
    allow(Selenium::WebDriver).to receive(:for).and_return(driver)
    allow(driver).to receive(:execute_script).with(/window.innerWidth/).and_return(
      [described_class::CARD_WIDTH, described_class::CARD_HEIGHT, described_class::CARD_WIDTH,
       described_class::CARD_HEIGHT]
    )
    allow(driver).to receive(:execute_script).with(described_class::ALL_IMAGES_LOADED_SCRIPT).and_return(true)
    allow(driver).to receive(:quit)
  end

  describe "#open_headless_driver!" do
    it "leaves the browser and driver to Selenium by default" do
      screenshotter

      expect(Selenium::WebDriver).to have_received(:for).with(:chrome, hash_including(service: nil))
    end

    it "uses the browser and driver named by CHROME_BIN and CHROMEDRIVER_PATH" do
      # Stubs reads on the real ENV, as replacing ENV with a Hash would lose ENV.true?
      # (config/initializers/00_env_boolean.rb)
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("CHROME_BIN").and_return("/usr/bin/chromium")
      allow(ENV).to receive(:[]).with("CHROMEDRIVER_PATH").and_return("/usr/bin/chromedriver")
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("CHROMEDRIVER_PATH").and_return("/usr/bin/chromedriver")
      service = instance_double(Selenium::WebDriver::Service)
      allow(Selenium::WebDriver::Service).to receive(:chrome).with(path: "/usr/bin/chromedriver").and_return(service)

      screenshotter

      expect(Selenium::WebDriver).to have_received(:for).with(
        :chrome, options: have_attributes(binary: "/usr/bin/chromium"), service: service
      )
    end
  end

  describe "loading pages from the local web server" do
    def browser_args
      args = nil
      allow(Selenium::WebDriver).to receive(:for) do |_, options:, **|
        args = options.args
        driver
      end
      described_class.new
      args
    end

    after { Rails.configuration.x.card_screenshot_local_host = nil }

    it "connects to this machine for the configured hostname" do
      Rails.configuration.x.card_screenshot_local_host = "votes.example.org"

      expect(browser_args).to include("--host-resolver-rules=MAP votes.example.org 127.0.0.1")
    end

    it "looks hostnames up as usual when none is configured" do
      expect(browser_args).not_to include(a_string_matching("host-resolver-rules"))
    end
  end

  describe "#screenshot" do
    it "wraps errors in ScreenshotError, keeping the url in the message and the original error as the cause" do
      allow(driver).to receive(:get).and_raise(Net::ReadTimeout)

      expect { screenshotter.screenshot("https://example.com/foo?card=true") }.to raise_error(
        CardScreenshotter::ScreenshotError, %r{https://example\.com/foo\?card=true}
      ) do |error|
        expect(error.cause).to be_a(Net::ReadTimeout)
      end
    end

    it "fails rather than screenshotting a page whose images have not loaded" do
      stub_const("CardScreenshotter::Utils::IMAGE_LOAD_TIMEOUT", 0.05)
      allow(driver).to receive(:get)
      allow(driver).to receive(:execute_script).with(described_class::ALL_IMAGES_LOADED_SCRIPT).and_return(false)
      allow(driver).to receive(:screenshot_as)

      expect { screenshotter.screenshot("https://example.com/foo?card=true") }.to raise_error(
        CardScreenshotter::ScreenshotError, %r{images did not all load.*https://example\.com/foo\?card=true}
      ) do |error|
        expect(error.cause).to be_a(Selenium::WebDriver::Error::TimeoutError)
      end
      expect(driver).not_to have_received(:screenshot_as)
    end

    it "waits for images that arrive after the page load event" do
      allow(driver).to receive(:get)
      allow(driver).to receive(:execute_script).with(described_class::ALL_IMAGES_LOADED_SCRIPT)
                                               .and_return(false, false, true)
      allow(driver).to receive(:screenshot_as).with(:png).and_return("png data")

      expect(screenshotter.screenshot("https://example.com")).to eq "png data"
    end
  end

  describe "#screenshot_and_save" do
    let(:path) { Rails.root.join("tmp/test_cards/example.png").to_s }

    after { FileUtils.rm_rf(Rails.root.join("tmp/test_cards")) }

    it "saves the screenshot" do
      allow(driver).to receive(:get)
      allow(driver).to receive(:screenshot_as).with(:png).and_return("png data")

      screenshotter.screenshot_and_save("https://example.com", path)

      expect(File.read(path)).to eq "png data"
    end

    it "retries with a fresh browser after a transient failure" do
      attempts = 0
      allow(driver).to receive(:get) do
        attempts += 1
        raise Net::ReadTimeout if attempts == 1
      end
      allow(driver).to receive(:screenshot_as).with(:png).and_return("png data")

      screenshotter.screenshot_and_save("https://example.com", path)

      # The browser is restarted between attempts to clear any wedged state
      expect(driver).to have_received(:quit).once
      expect(File.read(path)).to eq "png data"
    end

    it "reports to Sentry and skips the url once retries are exhausted so the batch can continue" do
      allow(driver).to receive(:get).and_raise(Net::ReadTimeout)
      allow(Sentry).to receive(:initialized?).and_return(true)
      allow(Sentry).to receive(:capture_exception)

      expect { screenshotter.screenshot_and_save("https://example.com", path) }.not_to raise_error

      expect(Sentry).to have_received(:capture_exception).with(instance_of(CardScreenshotter::ScreenshotError))
      expect(File.exist?(path)).to be false
    end
  end
end
