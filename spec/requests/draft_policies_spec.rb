# frozen_string_literal: true

require "spec_helper"

describe "Draft policies", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:staff) { create(:confirmed_user, staff: true) }
  let(:reader) { create(:confirmed_user) }
  let!(:draft) { create(:provisional_policy, name: "an example draft") }
  let!(:published) { create(:policy, name: "an example policy") }
  let(:member) { create(:member) }

  # A page that names both policies, so each spec shows the published one stays when the draft goes
  def expect_draft_only_for_staff(path)
    [nil, reader].each do |user|
      user ? sign_in(user) : sign_out(:user)
      get path
      expect(response.body).to include("an example policy")
      expect(response.body).not_to include("an example draft")
    end

    sign_in staff
    get path
    expect(response.body).to include("an example policy", "an example draft")
  end

  describe "pages about one draft" do
    before { create(:policy_person_distance, policy: draft, person: member.person) }

    it "are only there for staff" do
      paths = [policy_path(draft), history_policy_path(draft), drafts_policies_path, mpdream_info_feed_path(id: draft.id, format: :xml),
               member_policy_path(member.url_params.merge(id: draft.id))]
      paths.each do |path|
        sign_out :user
        expect { get path }.to raise_error(ActiveRecord::RecordNotFound), path
        sign_in reader
        expect { get path }.to raise_error(ActiveRecord::RecordNotFound), path
        sign_in staff
        get path
        expect(response).to have_http_status(:ok), path
      end
    end
  end

  it "are left out of a division's policies" do
    division = create(:division)
    create(:division_info, division: division)
    create(:whip, division: division)
    [draft, published].each { |policy| create(:policy_division, policy: policy, division: division) }

    expect_draft_only_for_staff division_path(division.url_params)
    sign_in reader
    get division_policies_path(division.url_params)
    expect(response.body).to include("an example policy")
    expect(response.body).not_to include("an example draft")
  end

  it "are left out of recent edits" do
    expect_draft_only_for_staff history_path
  end

  it "are left out of the edits on a person's page" do
    author = create(:confirmed_user)
    PaperTrail.request(whodunnit: author.id) { [draft, published].each { |policy| policy.update!(description: "changed") } }

    expect_draft_only_for_staff user_path(author)
  end

  it "are left out of a person's subscriptions" do
    [draft, published].each { |policy| reader.toggle_policy_watch(policy) }
    sign_in reader
    get user_subscriptions_path(reader)

    expect(response.body).to include("an example policy")
    expect(response.body).not_to include("an example draft")
  end

  it "are only linked from the policies page for staff" do
    get policies_path
    expect(response.body).not_to include(drafts_policies_path)

    sign_in staff
    get policies_path
    expect(response.body).to include(drafts_policies_path)
  end

  it "are left out of the API, even for staff" do
    get "/api/v1/policies.json", params: { key: staff.api_key }
    expect(response.parsed_body.pluck("name")).to eq ["an example policy"]
    expect { get "/api/v1/policies/#{draft.id}.json", params: { key: staff.api_key } }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "are left out of a division in the API, even for staff" do
    division = create(:division)
    [published, draft].each { |policy| create(:policy_division, division: division, policy: policy) }

    get "/api/v1/divisions/#{division.id}.json", params: { key: staff.api_key }

    expect(response.parsed_body["policy_divisions"].map { |connection| connection["policy"]["name"] }).to eq ["an example policy"]
  end

  describe "in search" do
    # The search each policy request sends to Elasticsearch, which CI doesn't run
    def policy_search
      body = { hits: { total: { value: 0, relation: "eq" }, hits: [] } }.to_json
      headers = { "Content-Type" => "application/json", "X-Elastic-Product" => "Elasticsearch" }
      sent = nil
      stub_request(:post, %r{/tvfy_(members|divisions)_test/_search}).to_return(headers: headers, body: body)
      stub_request(:post, %r{/tvfy_policies_test/_search}).to_return do |request|
        sent = request.body
        { headers: headers, body: body }
      end
      get search_path, params: { query: "example" }
      sent
    end

    it "are left out except for staff" do
      expect(policy_search).to include('"private":{"value":"published"}')
      sign_in staff
      expect(policy_search).not_to include('"private"')
    end
  end

  it "send no alerts to subscribers until they're published again" do
    [reader, staff].each { |user| [draft, published].each { |policy| user.toggle_policy_watch(policy) } }

    expect { AlertWatchesJob.perform_now(draft, draft.versions.last) }
      .to change { ActionMailer::Base.deliveries.map(&:to) }.by([[staff.email]])
    expect { AlertWatchesJob.perform_now(published, published.versions.last) }
      .to change { ActionMailer::Base.deliveries.size }.by(2)
  end
end
