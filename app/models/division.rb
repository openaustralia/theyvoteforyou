# frozen_string_literal: true

# == Schema Information
#
# Table name: divisions
#
#  id         :bigint           not null, primary key
#  clock_time :string(255)
#  date       :date             not null
#  debate_gid :text(65535)      not null
#  debate_url :text(65535)      not null
#  house      :string(255)      not null
#  motion     :text(65535)      not null
#  name       :text(65535)      not null
#  number     :integer          not null
#  proof      :boolean
#  source_url :text(65535)      not null
#  created_at :datetime
#  updated_at :datetime
#
# Indexes
#
#  division_date                                  (date)
#  division_date_2                                (date,number,house) UNIQUE
#  division_number                                (number)
#  house                                          (house)
#  index_divisions_on_id_and_date_and_clock_time  (id,date,clock_time)
#
class Division < ApplicationRecord
  # debate_gid is currently used to generate links to debates on openaustralia.org.au. It would be better
  # to use the debate_url field for that. Currently that's completely ignored as it's overridden
  # below.
  # TODO: Do a data migration so that the debate_url field is the openaustralia.org.au url and debate_gid can be removed

  searchkick index_name: "tvfy_divisions_#{Rails.env}", settings: SEARCHKICK_INDEX_SETTINGS
  has_one :division_info, dependent: :destroy
  has_many :whips, dependent: :destroy
  has_many :votes, dependent: :destroy
  has_many :policy_divisions, dependent: :destroy
  has_many :policies, through: :policy_divisions
  has_many :ai_policy_suggestions, dependent: :destroy
  has_many :ai_division_summaries, dependent: :destroy
  has_many :wiki_motions, -> { order(created_at: :desc, id: :desc) }, inverse_of: :division, dependent: :destroy
  has_and_belongs_to_many :bills

  delegate :turnout, :aye_majority, :rebellions, :majority, :majority_fraction, to: :division_info, allow_nil: true

  scope :in_date_range, ->(date_start, date_end) { where(date: date_start...date_end) }
  scope :in_house, ->(house) { where(house: house) }
  scope :in_parliament, ->(parliament) { where(date: (parliament[:from])...(parliament[:to])) }
  scope :possible_for_member, ->(member) { where(house: member.house).where(date: member.entered_house...member.left_house) }
  scope :edited, -> { joins(:wiki_motions).distinct }
  scope :unedited, -> { joins("LEFT JOIN wiki_motions ON wiki_motions.division_id = divisions.id").where(wiki_motions: { division_id: nil }) }

  def self.date_earliest_division
    Division.order(:date).first.date
  end

  def url_params
    {
      date: date,
      number: number,
      house: house
    }
  end

  def members_who_could_have_voted
    Member.current_on(date).where(house: house)
  end

  def wiki_motion
    wiki_motions.first
  end

  # Other divisions related to this one because they consider the same bills
  def related_divisions
    bills.map(&:divisions).flatten.uniq.reject { |d| d == self }
  end

  def whip_for_party(party)
    whips.find_by(party: party)
  end

  def self.most_recent_date
    order(date: :desc).first.date
  end

  def vote_for(member)
    vote_object_for(member) ? vote_object_for(member).vote : "absent"
  end

  # Not doing this via the database because we're assuming that all the votes have been
  # preloaded from the database using "includes"
  def vote_object_for(member)
    votes.find { |vote| vote.member_id == member.id }
  end

  def vote_for_person(person)
    member = person.member_in_division(self)
    if member
      vote_for(member)
    else
      # If person could not have attended the division
      "-"
    end
  end

  # These three fall back to false when the division_info cache hasn't been built
  # yet, so a missing cache degrades instead of raising. False therefore means
  # "no, or we don't know yet" - check outcome_known? before displaying it.
  def passed?
    return false if aye_majority.nil?

    tied? ? false : aye_majority >= 1
  end

  # Equal number of votes for the ayes and noes
  def tied?
    return false if aye_majority.nil?

    aye_majority.zero?
  end

  # Did everyone vote the same way?
  # TODO: Move this to division_info and delegate
  def unanimous?
    return false if turnout.nil?

    turnout.positive? && majority == turnout
  end

  # Has the division_info cache been built for this division yet?
  def outcome_known?
    !division_info.nil?
  end

  # Using whips cache to calculate this. Is this the best way?
  # TODO No. should use values from division_info
  def aye_votes
    whips.to_a.sum(&:aye_votes)
  end

  def aye_tells
    whips.to_a.sum(&:aye_tells)
  end

  def no_votes
    whips.to_a.sum(&:no_votes)
  end

  def no_tells
    whips.to_a.sum(&:no_tells)
  end

  def total_votes
    division_info&.turnout
  end

  def aye_votes_including_tells
    aye_votes + aye_tells
  end

  def no_votes_including_tells
    no_votes + no_tells
  end

  def possible_votes
    division_info&.possible_turnout
  end

  # Returns nil if otherwise we would get divide by zero
  def attendance_fraction
    total_votes.to_f / possible_votes if possible_votes.to_i.positive?
  end

  def edited?
    !wiki_motion.nil?
  end

  def name
    wiki_motion ? wiki_motion.title.strip : original_name
  end

  def original_name
    # For some reason some characters are stored in the database using html entities
    # rather than using unicode.
    HTMLEntities.new.decode(self[:name])
  end

  def motion
    text = if edited?
             wiki_motion.description.strip
           else
             ReverseMarkdown.convert(self[:motion])
           end
    # For some reason some characters are stored in the database using html entities
    # rather than using unicode.
    HTMLEntities.new.decode(text)
  end

  def original_motion
    self[:motion]
  end

  def history
    (wiki_motions + PaperTrail::Version.where(division_id: id)).sort_by(&:created_at).reverse
  end

  def last_edit
    history.first
  end

  def last_edited_at
    last_edit.created_at
  end

  def last_edited_by
    last_edit.is_a?(PaperTrail::Version) ? User.find(last_edit.whodunnit) : last_edit.user
  end

  def debate_url
    case house
    when "representatives"
      "https://www.openaustralia.org.au/debates/?id=#{oa_debate_id}"
    when "senate"
      "https://www.openaustralia.org.au/senate/?id=#{oa_debate_id}"
    else
      super
    end
  end

  def oa_debate_id
    # This probably won't generalise to the senate
    debate_gid.split("/")[2]
  end

  # TODO: We should really be doing any tidying up of the clock time in the loader and
  # we should make the field an actual time rather than a free text field
  def clock_time
    text = self[:clock_time]
    Time.zone.parse(text).strftime("%l:%M %p") if text.present?
  end

  def house_name
    house.capitalize
  end

  def full_house_name
    house == "representatives" ? "House of Representatives" : house_name
  end

  def policy_division(policy)
    policy_divisions.find_by!(policy_id: policy.id)
  end

  def build_wiki_motion(title, description, user, ai_assisted: nil, ai_model: nil)
    wiki_motions.new(title: title,
                     description: description,
                     user: user,
                     ai_assisted: ai_assisted,
                     ai_model: ai_model)
  end

  # Whether the current summary was drafted with AI. nil when unknown, including for divisions with no summary.
  def ai_assisted
    wiki_motion&.ai_assisted
  end

  def ai_model
    wiki_motion&.ai_model
  end

  # Filters on the current (latest) summary, in the same order as #wiki_motion. A nil value also matches divisions
  # that have no summary yet. "<=>" is MySQL's null-safe equals, so nil and booleans share one expression.
  def self.with_ai_assisted(value)
    where("(SELECT latest.ai_assisted FROM wiki_motions latest WHERE latest.division_id = divisions.id " \
          "ORDER BY latest.created_at DESC, latest.id DESC LIMIT 1) <=> ?", value)
  end

  # rubocop:disable Rails/OutputSafety
  def formatted_motion_text
    text = Division.render_markdown(motion)
    # This is a small hack to make links to an old site point to the new site
    text.gsub!(%r{<a href="http://publicwhip-(test|rails).openaustraliafoundation.org.au},
               "<a href=\"https://theyvoteforyou.org.au")

    # Since this is directly coming from the markdown renderer it
    # should be absent of any bad html so we can mark it as safe
    # TODO: We should be probably do an extra level of sanitisation on this so
    # we can avoid calling html_safe entirely
    text.html_safe
  end
  # rubocop:enable Rails/OutputSafety

  def self.render_markdown(text)
    # TODO: Don't reinstantiate the markdown renderer on each request
    md = Redcarpet::Markdown.new(Redcarpet::Render::HTML)
    md.render(text)
  end

  def self.next_month(month)
    (Date.parse("#{month}-01") + 1.month).to_s
  end
end
