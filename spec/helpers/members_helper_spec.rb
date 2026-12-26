# frozen_string_literal: true

require "spec_helper"

describe MembersHelper, type: :helper do
  describe "#member_rebellion_record_sentence" do
    context "when the associated person has not rebelled" do
      let(:member) do
        mock_model Member, person: mock_model(Person, rebellions_fraction: 0)
      end

      context "when they are a former member" do
        before { allow(member).to receive(:currently_in_parliament?).and_return false }

        it { expect(helper.member_rebellion_record_sentence(member)).to eq "Never rebelled" }
      end

      context "when they are a current member" do
        before { allow(member).to receive(:currently_in_parliament?).and_return true }

        it { expect(helper.member_rebellion_record_sentence(member)).to eq "Never rebels" }
      end
    end

    context "when the associated person has rebelled" do
      let(:member) do
        mock_model Member, person: mock_model(Person, rebellions_fraction: 0.5)
      end

      context "when they are a former member" do
        before { allow(member).to receive(:currently_in_parliament?).and_return false }

        it { expect(helper.member_rebellion_record_sentence(member)).to eq "Rebelled 50% of the time" }
      end

      context "when they are a current member" do
        before { allow(member).to receive(:currently_in_parliament?).and_return true }

        it { expect(helper.member_rebellion_record_sentence(member)).to eq "Rebels 50% of the time" }
      end
    end
  end

  describe "#member_type_party_place_sentence" do
    context "with a member currently in parliament" do
      let(:member) { create(:member, house: "representatives", party: "Pool", constituency: "Acme") }

      it do
        expect(helper.member_type_party_place_sentence(member)).to eq '<span class="org">Pool</span> <span class="title">Representative for <span class="electorate">Acme</span></span>'
      end
    end

    context "with a senator currently in parliament" do
      let(:member) { create(:member, house: "senate", party: "Pool", constituency: "NSW") }

      it do
        expect(helper.member_type_party_place_sentence(member)).to eq '<span class="org">Pool</span> <span class="title">Senator for <span class="electorate">NSW</span></span>'
      end
    end

    context "with a former member of parliament" do
      let(:member) { create(:member, house: "representatives", party: "Pool", constituency: "Acme", left_house: Date.new(2000, 1, 1)) }

      it do
        expect(helper.member_type_party_place_sentence(member)).to eq 'Former <span class="org">Pool</span> <span class="title">Representative for <span class="electorate">Acme</span></span>'
      end
    end

    context "with a former senator" do
      let(:member) { create(:member, house: "senate", party: "Pool", constituency: "NSW", left_house: Date.new(2000, 1, 1)) }

      it do
        expect(helper.member_type_party_place_sentence(member)).to eq 'Former <span class="org">Pool</span> <span class="title">Senator for <span class="electorate">NSW</span></span>'
      end
    end
  end

  describe "portraits" do
    let(:with_portrait) do
      build_stubbed(:member, person: build_stubbed(:person, large_image_url: "https://example.com/l.jpg"))
    end
    let(:without_portrait) do
      build_stubbed(:member, person: build_stubbed(:person, large_image_url: nil, small_image_url: nil))
    end

    describe "#member_image" do
      it "shows the portrait when there is one" do
        expect(helper.member_image(with_portrait, :large))
          .to include("/system/portraits/large/#{with_portrait.person.id}.jpg")
      end

      it "falls back to a placeholder at the same size rather than leaving a hole" do
        html = helper.member_image(without_portrait, :large, alt: "Photo of Example Person", class: "photo")

        expect(html).to include("generic-person", 'width="88" height="118"', 'class="photo"')
        expect(html).not_to include("Photo of")
      end
    end

    describe "#lazy_member_image" do
      it "leaves the portrait to load when it scrolls into view, or straight away without JavaScript" do
        html = Capybara.string(helper.lazy_member_image(with_portrait, :large, class: "member-photo", size: "85x114"))
        source = "/system/portraits/large/#{with_portrait.person.id}.jpg"

        expect(html).to have_css("img.member-photo.lazy[data-original='#{source}'][width='85']")
        expect(html).to have_css("noscript img.member-photo[src='#{source}']", visible: :all)
      end

      it "falls back to a smaller portrait at the size asked for" do
        person = build_stubbed(:person, large_image_url: nil, small_image_url: "https://example.com/s.jpg")
        html = helper.lazy_member_image(build_stubbed(:member, person: person), :large, size: "85x114")

        expect(html).to include("/system/portraits/small/#{person.id}.jpg", 'width="85" height="114"')
      end

      it "falls back to a placeholder at the size asked for" do
        html = helper.lazy_member_image(without_portrait, :large, class: "member-photo", size: "85x114")

        expect(html).to include("generic-person", 'width="85" height="114"')
        expect(html).not_to include("lazy")
      end
    end
  end
end
