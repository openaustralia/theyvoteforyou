# frozen_string_literal: true

require "spec_helper"

describe User do
  describe "checking the email domain" do
    let(:api_url) { "https://api.usercheck.com/domain/mailinator.com" }

    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      ENV["USERCHECK_API_KEY"] = "test-key"
      stub_request(:get, api_url).to_return(status: 200, body: { disposable: true }.to_json)
    end

    after { ENV.delete("USERCHECK_API_KEY") }

    it "rejects a new sign-up at a disposable email domain, and says who to contact" do
      user = build(:user, email: "jane@mailinator.com")

      expect(user).not_to be_valid
      expect(user.errors[:email].to_sentence).to include("temporary email address")
      expect(user.errors[:email].to_sentence).to include(Rails.configuration.contact_email)
    end

    ["jane.citizen", "jane.citizen.mailinator.com", "jane@", "@mailinator.com"].each do |not_an_address|
      it "sends nothing for #{not_an_address.inspect}, which is not an address, so typed text stays here" do
        user = build(:user, email: not_an_address)

        expect(user).not_to be_valid
        expect(a_request(:any, /usercheck/)).not_to have_been_made
      end
    end

    it "lets a sign-up through when the lookup fails" do
      stub_request(:get, api_url).to_return(status: 500)

      expect(build(:user, email: "jane@mailinator.com")).to be_valid
    end

    it "checks nothing and rejects no one without an API key" do
      ENV.delete("USERCHECK_API_KEY")

      expect(build(:user, email: "jane@mailinator.com")).to be_valid
      expect(a_request(:any, /usercheck/)).not_to have_been_made
    end

    it "does not check the system user, which has no email" do
      expect(described_class.system).to be_persisted
      expect(a_request(:any, /usercheck/)).not_to have_been_made
    end

    context "with an existing account at a disposable domain" do
      let!(:user) do
        ENV.delete("USERCHECK_API_KEY") # signed up before the check was switched on
        create(:confirmed_user, email: "jane@mailinator.com").tap { ENV["USERCHECK_API_KEY"] = "test-key" }
      end

      it "can still change its name and password" do
        expect(user.update(name: "Jane Citizen", password: "a-new-password")).to be true
      end

      it "cannot change to another disposable address" do
        expect(user.update(email: "other@mailinator.com")).to be false
      end
    end

    context "with an existing account at a clean domain" do
      before do
        stub_request(:get, "https://api.usercheck.com/domain/example.org")
          .to_return(status: 200, body: { disposable: false }.to_json)
      end

      it "can change to another clean address" do
        user = create(:confirmed_user)

        expect(user.update(email: "jane@example.org")).to be true
      end
    end
  end
end
