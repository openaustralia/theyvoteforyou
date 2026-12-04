# frozen_string_literal: true

# == Schema Information
#
# Table name: announcements
#
#  id         :bigint           not null, primary key
#  body       :text(65535)      not null
#  ends_at    :datetime
#  published  :boolean          default(FALSE), not null
#  starts_at  :datetime
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

# A message staff publish to show as a bar across the top of the site. The body is HTML, which is sanitised when shown.
class Announcement < ApplicationRecord
  validates :body, presence: true
  validate :ends_after_it_starts

  # Published, and inside its optional start and end times
  scope :live, lambda { |at = Time.current|
    where(published: true)
      .where("starts_at IS NULL OR starts_at <= ?", at)
      .where("ends_at IS NULL OR ends_at > ?", at)
  }

  # Only one announcement shows at a time: the one that started most recently. An announcement with no start counts
  # from when it was created, and editing one does not change that.
  def self.current
    live.order(Arel.sql("COALESCE(starts_at, created_at) DESC"), id: :desc).first
  end

  # Remembered in a cookie when someone dismisses the bar. It changes when the announcement is edited, so an edited
  # announcement shows again to people who dismissed the old text.
  def dismissal_key
    "#{id}-#{updated_at.strftime('%s%6N')}"
  end

  private

  def ends_after_it_starts
    return if starts_at.blank? || ends_at.blank? || ends_at > starts_at

    errors.add(:ends_at, "must be after the start")
  end
end
