# frozen_string_literal: true

require "spec_helper"

describe "Error pages", type: :request do
  # Handle errors as production does, rather than raising them in the spec
  around do |example|
    config = Rails.application.env_config
    original = config.slice("action_dispatch.show_exceptions", "action_dispatch.show_detailed_exceptions")
    config.merge!("action_dispatch.show_exceptions" => :all, "action_dispatch.show_detailed_exceptions" => false)
    example.run
  ensure
    config.merge!(original)
  end

  it "shows the error page to someone whose browser asked for a page" do
    get "/no-such-page"

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("<html")
  end

  %w[/system/portraits/large/1.jpg /apple-touch-icon.png /no-such-file.unknown].each do |path|
    it "answers #{path} with a plain 404 when it's missing" do
      get path, headers: { "Accept" => "image/avif,image/webp,image/*,*/*;q=0.8" }

      expect(response).to have_http_status(:not_found)
    end
  end

  it "answers an API request for something that doesn't exist with a plain 404" do
    get "/api/v1/policies/0.json", params: { key: create(:user).api_key }

    expect(response).to have_http_status(:not_found)
    expect(response.body).to be_empty
  end

  it "answers a failure that isn't in a page with a plain 500" do
    # Nobody has a person without any time in parliament, so asking for one's name fails
    get "/api/v1/people/#{create(:person).id}.json", params: { key: create(:user).api_key }

    expect(response).to have_http_status(:internal_server_error)
    expect(response.body).to be_empty
  end
end
