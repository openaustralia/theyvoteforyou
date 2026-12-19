# frozen_string_literal: true

# == Schema Information
#
# Table name: whips
#
#  id               :bigint           not null, primary key
#  abstention_votes :integer          not null
#  aye_tells        :integer          not null
#  aye_votes        :integer          not null
#  both_votes       :integer          not null
#  no_tells         :integer          not null
#  no_votes         :integer          not null
#  party            :string(200)      not null
#  possible_votes   :integer          not null
#  whip_guess       :string(10)       not null
#  created_at       :datetime
#  updated_at       :datetime
#  division_id      :integer          not null
#
# Indexes
#
#  division_id  (division_id,party) UNIQUE
#
class Whip < ApplicationRecord
  belongs_to :division

  def self.update_all!
    update_divisions!(nil)
  end

  # Rebuild the whip cache for just these divisions. Pass nil to rebuild them all.
  def self.update_divisions!(division_ids)
    division_ids = Array(division_ids) if division_ids
    return if division_ids && division_ids.empty?

    all_possible_votes = possible_votes_per_party(division_ids)
    all_votes = calc_all_votes_per_party2(division_ids)

    all_possible_votes.each_key do |division_id, party|
      votes = all_votes[[division_id, party]]
      possible_votes = all_possible_votes[[division_id, party]]

      whip = Whip.find_or_initialize_by(division_id: division_id, party: party)

      if votes
        whip.aye_votes = votes[["aye", 0]] || 0
        whip.aye_tells = votes[["aye", 1]] || 0
        whip.no_votes = votes[["no", 0]] || 0
        whip.no_tells = votes[["no", 1]] || 0
        whip.both_votes = votes[["both", 0]] || 0
        whip.abstention_votes = votes[["abstention", 0]] || 0
      else
        whip.aye_votes = 0
        whip.aye_tells = 0
        whip.no_votes = 0
        whip.no_tells = 0
        whip.both_votes = 0
        whip.abstention_votes = 0
      end

      whip.possible_votes = possible_votes || 0
      whip.whip_guess = whip.calc_whip_guess
      whip.save!
    end
  end

  def calc_whip_guess
    if whipless? || free_vote?
      "none"
    else
      Whip.calc_whip_guess(aye_votes_including_tells, no_votes_including_tells, abstention_votes)
    end
  end

  def self.calc_whip_guess(ayes, noes, abstentions)
    if ayes > noes && ayes > abstentions
      "aye"
    elsif noes > ayes && noes > abstentions
      "no"
    elsif abstentions > ayes && abstentions > noes
      "abstention"
    else
      "unknown"
    end
  end

  def self.possible_votes_per_party(division_ids = nil)
    scope = Division.joins("LEFT JOIN members ON divisions.house = members.house AND members.entered_house <= divisions.date AND divisions.date < members.left_house")
    scope = scope.where(divisions: { id: division_ids }) if division_ids
    scope.group("divisions.id", :party).count
  end

  def self.calc_all_votes_per_party(division_ids = nil)
    scope = Division.joins(votes: :member)
    scope = scope.where(divisions: { id: division_ids }) if division_ids
    scope.group("divisions.id", :party, :vote, :teller).count
  end

  def self.calc_all_votes_per_party2(division_ids = nil)
    r = {}
    calc_all_votes_per_party(division_ids).each do |k, count|
      division_id, party, vote, teller = k
      votes = r[[division_id, party]] || {}
      votes[[vote, teller]] = count
      r[[division_id, party]] = votes
    end
    r
  end

  # TODO: Move the info about which votes are free to the database
  # rubocop:disable Lint/DuplicateBranch
  def free_vote?
    # Free votes from 2006 and onwards. This list from Appendix 3 of
    # http://parlinfo.aph.gov.au/parlInfo/search/display/display.w3p;query=Id%3A%22library%2Fprspub%2FCQOS6%22
    # TODO: Do we need to restrict this to only these parties? Are these votes free for all parties?

    # The ALP decided at national conference to have a free vote on gay marriage
    # See http://www.abc.net.au/news/2011-12-03/labor-votes-for-conscience-vote-on-same-sex-marriage/3710828

    case division.house
    when "representatives"
      # Therapeutic Goods Amendment (Repeal of Ministerial Responsibility for Approval of  RU486) Bill 2005
      if division.date == Date.new(2006, 2, 16)
        ["Liberal Party", "National Party", "Australian Labor Party", "Australian Democrats"].include?(party)
      # Prohibition of Human Cloning for Reproduction and the Regulation of Human Embryo Research Amendment Bill
      elsif division.date == Date.new(2006, 12, 6)
        ["Liberal Party", "National Party", "Australian Labor Party", "Australian Democrats"].include?(party)
      # Same sex marriage
      elsif division.date == Date.new(2012, 9, 19) && division.number == 1
        party == "Australian Labor Party"
      # Marriage Amendment (Definition and Religious Freedoms) Bill 2017
      elsif division.date == Date.new(2017, 12, 7)
        # Assuming that only the two major parties had a free vote
        ["Liberal Party", "National Party", "Australian Labor Party"].include?(party)
      # Mitochondrial Donation Law Reform (Maeve's Law) Bill 2021
      # See https://www.theguardian.com/australia-news/2021/dec/01/controversial-mitochondrial-donation-legalised-after-conscience-vote
      elsif division.date == Date.new(2021, 12, 1) && division.number == 3
        ["Liberal Party", "National Party", "Liberal National Party", "Australian Labor Party"].include?(party)
      # Restoring Territory Rights Bill 2022
      elsif division.date == Date.new(2022, 8, 3) && division.number == 3
        ["Liberal Party", "National Party", "Liberal National Party", "Australian Labor Party"].include?(party)
      end
    when "senate"
      # Therapeutic Goods Amendment (Repeal of Ministerial Responsibility for Approval of  RU486) Bill 2005
      if division.date == Date.new(2006, 2, 9) && division.number >= 3
        ["Liberal Party", "National Party", "Australian Labor Party", "Australian Democrats"].include?(party)
      # Prohibition of Human Cloning for Reproduction and the Regulation of Human Embryo Research Amendment Bill 2006
      elsif division.date == Date.new(2006, 11, 7) && (division.number == 1 || division.number >= 4)
        ["Liberal Party", "National Party", "Australian Labor Party", "Australian Democrats"].include?(party)
      # Same sex marriage
      elsif division.date == Date.new(2012, 9, 20) && division.number == 5
        party == "Australian Labor Party"
      # Same sex marriage
      elsif division.date == Date.new(2013, 6, 20) && division.number == 2
        party == "Australian Labor Party"
      # Marriage Amendment (Definition and Religious Freedoms) Bill 2017
      elsif division.date == Date.new(2017, 11, 28) && [1, 2, 4, 5, 6, 7, 9].include?(division.number)
        # Assuming that only the two major parties had a free vote
        ["Liberal Party", "National Party", "Australian Labor Party"].include?(party)
      # Marriage Amendment (Definition and Religious Freedoms) Bill 2017
      elsif division.date == Date.new(2017, 11, 29) && [1, 2, 4, 7].include?(division.number)
        # Assuming that only the two major parties had a free vote
        ["Liberal Party", "National Party", "Australian Labor Party"].include?(party)
      elsif division.date == Date.new(2018, 8, 15) && division.number == 8
        ["Liberal Party", "National Party", "Australian Labor Party", "Pauline Hanson's One Nation Party"].include?(party)
      elsif division.date == Date.new(2018, 12, 4) && division.number == 12
        party == "Liberal Party"
      elsif division.date == Date.new(2019, 10, 16) && division.number == 3
        # Congratulate NSW on decriminalising abortion
        party == "Liberal Party" # Probably other parties too, but the Libs were the only party with 'rebellions'
      # Mitochondrial Donation Law Reform (Maeve's Law) Bill 2021
      # See https://www.theguardian.com/australia-news/2021/dec/01/controversial-mitochondrial-donation-legalised-after-conscience-vote
      elsif division.date == Date.new(2022, 2, 9) && division.number >= 5
        ["Liberal Party", "National Party", "Liberal National Party", "Australian Labor Party"].include?(party)
      elsif division.date == Date.new(2022, 2, 10) && [6, 8, 9, 10].include?(division.number)
        ["Liberal Party", "National Party", "Liberal National Party", "Australian Labor Party"].include?(party)
      # Restoring Territory Rights Bill 2022
      elsif division.date == Date.new(2022, 11, 24) && division.number == 1
        ["Liberal Party", "National Party", "Australian Labor Party", "Pauline Hanson's One Nation Party"].include?(party)
      elsif division.date == Date.new(2022, 12, 1) && [11, 12].include?(division.number)
        ["Liberal Party", "National Party", "Australian Labor Party", "Pauline Hanson's One Nation Party"].include?(party)
      end
    end
    # rubocop:enable Lint/DuplicateBranch
  end

  # TODO: combine methods free? and free_votes? into one. They do pretty much the same thing.
  def free?
    whip_guess == "none"
  end

  def attendance_fraction
    total_votes.to_f / possible_votes unless possible_votes.zero?
  end

  def unanimous?
    aye_votes_including_tells == total_votes ||
      no_votes_including_tells == total_votes
  end

  def total_votes
    aye_votes_including_tells + no_votes_including_tells + both_votes + abstention_votes
  end

  def aye_votes_including_tells
    aye_votes + aye_tells
  end

  def no_votes_including_tells
    no_votes + no_tells
  end

  def party_object
    @party_object ||= Party.new(name: party)
  end

  def party_name
    party_object.long_name
  end

  delegate :whipless?, to: :party_object
end
