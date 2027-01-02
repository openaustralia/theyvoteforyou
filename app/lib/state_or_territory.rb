# frozen_string_literal: true

# The states and territories senators represent, found by any name people use for them or by postcode. Called this
# rather than State to leave that name free for the state parliaments work.
class StateOrTerritory
  # The constituency OpenAustralia.org.au gives a senator => the other names for it
  NAMES = {
    "ACT" => ["Australian Capital Territory"],
    "NSW" => ["New South Wales"],
    "NT" => ["Northern Territory"],
    "Queensland" => ["QLD"],
    "SA" => ["South Australia"],
    "Tasmania" => ["TAS"],
    "Victoria" => ["VIC"],
    "WA" => ["Western Australia"]
  }.freeze

  POSTCODES = {
    "ACT" => [200..299, 2600..2618, 2900..2920],
    "NSW" => [1000..2599, 2619..2899, 2921..2999],
    "NT" => [800..999],
    "Queensland" => [4000..4999, 9000..9999],
    "SA" => [5000..5999],
    "Tasmania" => [7000..7999],
    "Victoria" => [3000..3999, 8000..8999],
    "WA" => [6000..6999]
  }.freeze

  # Where the ranges above don't match the electorates in openaustralia-parser's data/postcodes.csv, either because the
  # postcode crosses a border or because an external territory votes with a mainland one
  POSTCODE_EXCEPTIONS = {
    872 => %w[NT SA WA],
    2406 => %w[NSW Queensland],
    2540 => %w[NSW ACT], # Jervis Bay
    2611 => %w[ACT NSW],
    2618 => %w[ACT NSW],
    2620 => %w[NSW ACT],
    2899 => %w[ACT], # Norfolk Island
    3585 => %w[Victoria NSW],
    3586 => %w[Victoria NSW],
    3644 => %w[Victoria NSW],
    3691 => %w[Victoria NSW],
    3707 => %w[Victoria NSW],
    4375 => %w[Queensland NSW],
    4377 => %w[Queensland NSW],
    4380 => %w[Queensland NSW],
    4383 => %w[Queensland NSW],
    4385 => %w[Queensland NSW],
    6798 => %w[NT], # Christmas Island
    6799 => %w[NT] # Cocos (Keeling) Islands
  }.freeze

  attr_reader :constituency

  def self.all
    NAMES.keys.map { |constituency| new(constituency) }
  end

  # Finds the one named in a search, such as "NSW", "new south wales" or "senators for NSW"
  def self.in_search(query)
    name = query.downcase.gsub(/\b(?:senators?|for|from|in)\b/, " ").squish
    all.find { |state| state.names.any? { |n| n.casecmp?(name) } }
  end

  # More than one when the postcode crosses a border
  def self.for_postcode(postcode)
    number = postcode.to_i
    constituencies = POSTCODE_EXCEPTIONS[number] ||
                     POSTCODES.select { |_, ranges| ranges.any? { |range| range.cover?(number) } }.keys.first(1)
    constituencies.map { |constituency| new(constituency) }
  end

  def initialize(constituency)
    @constituency = constituency
  end

  def names
    [constituency, *NAMES.fetch(constituency)]
  end

  def full_name
    names.max_by(&:length)
  end

  # "the Northern Territory", but "New South Wales"
  def name_in_sentence
    full_name.end_with?("Territory") ? "the #{full_name}" : full_name
  end

  def current_senators
    Member.current.in_house("senate").where(constituency: constituency)
          .includes(person: { members: :member_info }).order(:last_name, :first_name)
  end
end
