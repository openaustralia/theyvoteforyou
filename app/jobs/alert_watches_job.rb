# frozen_string_literal: true

class AlertWatchesJob < ApplicationJob
  queue_as :default

  def perform(policy, version)
    policy.watches.each do |watch|
      # A subscription to a policy that has gone back to draft is kept, but quiet until it's published again
      next unless PolicyPolicy.new(watch.user, policy).show?

      AlertMailer.policy_updated(policy, version, watch.user).deliver
    end
  end
end
