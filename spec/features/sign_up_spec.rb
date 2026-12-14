# frozen_string_literal: true

require "spec_helper"

describe "Signing up", type: :feature do
  before do
    create(:member)
  end

  it "with valid details" do
    visit "/"
    click_on "Sign up"
    expect(page).to have_text "Sign up to help unlock parliament"
    within("#new_user") do
      fill_in "Email", with: "henare@oaf.org.au"
      fill_in "Username", with: "Henare Degan"
      fill_in "Password", with: "password"
    end
    click_on "Sign up"
    expect(page).to have_text "now check your inbox"
    expect(unread_emails_for("henare@oaf.org.au").size).to be 1
    open_last_email_for("henare@oaf.org.au")
    expect(current_email).to have_subject("Confirm your email address")
    click_email_link_matching(/confirm/)
    expect(find(".account-nav")).to have_text("Henare Degan")
    expect(page).to have_text "Welcome!"
  end

  context "with an email address at a disposable domain" do
    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      ENV["USERCHECK_API_KEY"] = "test-key"
      stub_request(:get, "https://api.usercheck.com/domain/mailinator.com")
        .to_return(status: 200, body: { disposable: true }.to_json)
    end

    after { ENV.delete("USERCHECK_API_KEY") }

    it "explains why, who to contact, and sends no confirmation email" do
      visit new_user_registration_path
      within("#new_user") do
        fill_in "Email", with: "jane@mailinator.com"
        fill_in "Username", with: "Jane Citizen"
        fill_in "Password", with: "password"
      end
      click_on "Sign up"

      expect(page).to have_text "That looks like a temporary email address"
      expect(page).to have_text Rails.configuration.contact_email
      expect(page).to have_no_text "now check your inbox"
      expect(unread_emails_for("jane@mailinator.com")).to be_empty
    end
  end
end
