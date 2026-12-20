# frozen_string_literal: true

require "spec_helper"

# PlausibleProxy in config/application.rb serves Plausible analytics through our own domain.
# See https://plausible.io/docs/proxy/introduction
describe "Plausible analytics proxy", type: :request do
  it "fetches the analytics script from plausible.io" do
    stub = stub_request(:get, "https://plausible.io/js/script.outbound-links.js")
           .to_return(status: 200, body: "// script", headers: { "Content-Type" => "application/javascript" })

    get "/js/script.outbound-links.js"

    expect(response).to have_http_status(:ok)
    expect(response.body).to eq "// script"
    expect(stub).to have_been_requested
  end

  it "sends events to plausible.io without our cookies" do
    stub = stub_request(:post, "https://plausible.io/api/event")
           .with(body: '{"n":"pageview"}') { |request| request.headers["Cookie"].blank? }
           .to_return(status: 202, body: "ok")

    post "/api/event", params: '{"n":"pageview"}',
                       headers: { "Content-Type" => "text/plain", "Cookie" => "_session=placeholder" }

    expect(response).to have_http_status(:accepted)
    expect(stub).to have_been_requested
  end

  it "leaves other requests to the app" do
    get "/help/research"

    expect(response).to have_http_status(:ok)
    expect(WebMock).not_to have_requested(:any, /plausible\.io/)
  end
end
