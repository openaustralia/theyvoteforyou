# frozen_string_literal: true

require "spec_helper"

describe StateOrTerritory do
  describe ".in_search" do
    it "finds each one by its short and long names" do
      { "ACT" => "Australian Capital Territory", "NSW" => "New South Wales", "NT" => "Northern Territory",
        "QLD" => "Queensland", "SA" => "South Australia", "Tas" => "Tasmania", "Vic" => "Victoria",
        "WA" => "Western Australia" }.each do |short, long|
        expect(described_class.in_search(short).full_name).to eq long
        expect(described_class.in_search(long.downcase).full_name).to eq long
      end
    end

    it "ignores the words people put around it" do
      expect(described_class.in_search("senators for Tas").constituency).to eq "Tasmania"
      expect(described_class.in_search("NT senator").constituency).to eq "NT"
    end

    it "leaves other searches alone" do
      ["", "senator", "Victoria Example", "South"].each { |query| expect(described_class.in_search(query)).to be_nil }
    end
  end

  describe ".for_postcode" do
    def constituencies(postcode)
      described_class.for_postcode(postcode).map(&:constituency)
    end

    it "finds the state or territory, including the ACT's postcodes inside NSW's range" do
      { "0200" => "ACT", "0800" => "NT", "2000" => "NSW", "2600" => "ACT", "2619" => "NSW", "2905" => "ACT", "2921" => "NSW",
        "3000" => "Victoria", "4000" => "Queensland", "5000" => "SA", "6000" => "WA", "7000" => "Tasmania" }
        .each { |postcode, constituency| expect(constituencies(postcode)).to eq [constituency] }
    end

    it "finds every one a postcode covers" do
      expect(constituencies("0872")).to eq %w[NT SA WA]
      expect(constituencies("2620")).to eq %w[NSW ACT]
    end

    it "finds the one an external territory votes with" do
      expect(constituencies("2899")).to eq ["ACT"]
      expect(constituencies("6799")).to eq ["NT"]
    end

    it "finds nothing for a postcode outside every range" do
      expect(constituencies("0000")).to eq []
    end
  end
end
