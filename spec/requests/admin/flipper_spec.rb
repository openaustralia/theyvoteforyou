# frozen_string_literal: true

require "spec_helper"

# flipper-ui guards its forms with rack-protection's AuthenticityToken, so a
# request from another site can't switch a feature flag for an admin.
# See https://github.com/sinatra/sinatra/tree/main/rack-protection
describe "Admin feature flags", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:feature_path) { "/admin/flipper/features/example_feature" }

  before do
    Flipper.add(:example_feature)
    sign_in create(:confirmed_user, admin: true)
  end

  def form_token
    get feature_path
    response.body[/name="authenticity_token" value="([^"]+)"/, 1]
  end

  it "switches a flag on from the form" do
    post "#{feature_path}/boolean", params: { action: "Enable", authenticity_token: form_token }

    expect(response).to redirect_to(feature_path)
    expect(Flipper.enabled?(:example_feature)).to be(true)
  end

  it "refuses a change without the form's token" do
    form_token
    post "#{feature_path}/boolean", params: { action: "Enable" }

    expect(response).to have_http_status(:forbidden)
    expect(Flipper.enabled?(:example_feature)).to be(false)
  end
end
