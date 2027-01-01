# frozen_string_literal: true

class PeopleDistancesController < ApplicationController
  def show
    member1 = Member.find_with_url_params(house: params[:house], mpc: params[:mpc], mpn: params[:mpn])
    member2 = Member.find_with_url_params(house: params[:house2], mpc: params[:mpc2], mpn: params[:mpn2])
    return render "members/member_not_found", status: :not_found if member1.nil? || member2.nil?

    canonical_member1 = member1.person.latest_member
    canonical_member2 = member2.person.latest_member
    if canonical_member1 != member1 || canonical_member2 != member2
      redirect_to canonical_member1.url_params.merge(
        mpc2: canonical_member2.url_electorate.downcase,
        mpn2: canonical_member2.url_name.downcase
      )
      return
    end

    @person_distance = PeopleDistance.find_by(person1: member1.person, person2: member2.person)

    policy_ids_at_least_once_differently = PolicyDivision.where(division: @person_distance.divisions_different).published.group(:policy_id).pluck(:policy_id).to_set
    policy_ids_at_least_once_same = PolicyDivision.where(division: @person_distance.divisions_same).published.group(:policy_id).pluck(:policy_id).to_set
    policy_ids_different_and_same = policy_ids_at_least_once_differently & policy_ids_at_least_once_same
    policy_ids_all_different = policy_ids_at_least_once_differently - policy_ids_different_and_same
    policy_ids_all_same = policy_ids_at_least_once_same - policy_ids_different_and_same

    # We're also filtering out any policies for which one of the two people has a "not enough information" category
    @policies_all_same = Policy.find(policy_ids_all_same.to_a).select do |policy|
      ppd1 = PolicyPersonDistance.find_by(policy: policy, person: member1.person)
      ppd2 = PolicyPersonDistance.find_by(policy: policy, person: member2.person)
      ppd1.category != :not_enough && ppd2.category != :not_enough
    end
    @policies_all_different = Policy.find(policy_ids_all_different.to_a).select do |policy|
      ppd1 = PolicyPersonDistance.find_by(policy: policy, person: member1.person)
      ppd2 = PolicyPersonDistance.find_by(policy: policy, person: member2.person)
      ppd1.category != :not_enough && ppd2.category != :not_enough
    end
    @policies_different_and_same = Policy.find(policy_ids_different_and_same.to_a).select do |policy|
      ppd1 = PolicyPersonDistance.find_by(policy: policy, person: member1.person)
      ppd2 = PolicyPersonDistance.find_by(policy: policy, person: member2.person)
      ppd1.category != :not_enough && ppd2.category != :not_enough
    end

    # Sort by name
    @policies_all_same.sort_by! { |p| p.name.downcase }
    @policies_all_different.sort_by! { |p| p.name.downcase }
    @policies_different_and_same.sort_by! { |p| p.name.downcase }

    return if params[:card].nil?

    render "card/people_distance_card", layout: "card_layout"
  end

  def policy
    member1 = Member.find_with_url_params(house: params[:house], mpc: params[:mpc], mpn: params[:mpn])
    member2 = Member.find_with_url_params(house: params[:house2], mpc: params[:mpc2], mpn: params[:mpn2])
    return render "members/member_not_found", status: :not_found if member1.nil? || member2.nil?

    @policy = policy_scope(Policy).find(params[:id])

    canonical_member1 = member1.person.latest_member
    canonical_member2 = member2.person.latest_member
    if canonical_member1 != member1 || canonical_member2 != member2
      # TODO: Redirect to correct page
      redirect_to canonical_member1.url_params.merge(
        mpc2: canonical_member2.url_electorate.downcase,
        mpn2: canonical_member2.url_name.downcase
      )
      return
    end
    # TODO: Preload some associations to speed up queries
    # If these two people were never in the same house at the same time then there's
    # nothing to compare so return a 404
    @person_distance = PeopleDistance.find_by!(person1: member1.person, person2: member2.person)
    # If either person has no distance for this policy, for instance because they weren't
    # in parliament for any of its votes, then return a 404
    @policy_person_distance1 = PolicyPersonDistance.find_by!(policy: @policy, person: @person_distance.person1)
    @policy_person_distance2 = PolicyPersonDistance.find_by!(policy: @policy, person: @person_distance.person2)
    # TODO: Probably don't need both @person_distance and people. Refactor to get rid of one
    @people = Person.includes(:members).find([member1.person_id, member2.person_id])
  end
end
