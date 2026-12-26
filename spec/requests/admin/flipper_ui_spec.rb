# frozen_string_literal: true

require "spec_helper"

# flipper-ui passes feature descriptions through the sanitize gem before showing them.
describe "Feature flag admin pages", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:description) do
    '<b style="color: red">Bold</b> <a href="https://example.org/">link</a><script>alert("x")</script>'
  end

  around do |example|
    config = Flipper::UI.configuration
    original = config.descriptions_source
    config.descriptions_source = ->(_keys) { { "example_flag" => description } }
    example.run
  ensure
    config.descriptions_source = original
  end

  before do
    Flipper.add(:example_flag)
    sign_in create(:confirmed_user, admin: true)
  end

  it "keeps basic formatting in the list but drops links, styles and scripts" do
    get "/admin/flipper/features"

    expect(response.body).to include("<b>Bold</b> link")
    expect(response.body).not_to include('alert("x")')
  end

  it "keeps basic formatting and links on the feature page but drops styles and scripts" do
    get "/admin/flipper/features/example_flag"

    expect(response.body).to include('<b>Bold</b> <a href="https://example.org/" rel="nofollow">link</a>')
    expect(response.body).not_to include('alert("x")')
  end
end
