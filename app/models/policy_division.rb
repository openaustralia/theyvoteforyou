# frozen_string_literal: true

# == Schema Information
#
# Table name: policy_divisions
#
#  id          :bigint           not null, primary key
#  vote        :string(10)       not null
#  created_at  :datetime
#  updated_at  :datetime
#  division_id :integer
#  policy_id   :integer          not null
#
# Indexes
#
#  dream_id                                             (policy_id)
#  index_policy_divisions_on_division_id                (division_id)
#  index_policy_divisions_on_division_id_and_policy_id  (division_id,policy_id) UNIQUE
#

# TODO: Should this be renamed to PolicyVote? Would that be clearer?
class PolicyDivision < ApplicationRecord
  # Using proc form of meta so that associated IDs are set on create as well
  # See https://github.com/airblade/paper_trail/issues/185#issuecomment-11781496 for more details
  has_paper_trail meta: { policy_id: proc(&:policy_id), division_id: proc(&:division_id) }
  belongs_to :policy
  belongs_to :division
  validates :vote, inclusion: { in: %w[aye3 aye no no3] }
  validates :policy_id, uniqueness: { scope: :division_id }
  after_destroy :alert_policy_watches
  after_save    :alert_policy_watches

  delegate :name, :house, :house_name, :date, :number, to: :division

  scope :published, -> { joins(:policy).merge(Policy.published) }

  def self.vote_without_strong(vote)
    case vote
    when "aye3"
      "aye"
    when "no3"
      "no"
    else
      vote
    end
  end

  def strong_vote?
    %w[aye3 no3].include?(vote)
  end

  private

  def alert_policy_watches
    policy.alert_watches(versions.last)
  end
end
