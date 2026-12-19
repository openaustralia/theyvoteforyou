# frozen_string_literal: true

# == Schema Information
#
# Table name: watches
#
#  id             :bigint           not null, primary key
#  watchable_type :string(255)
#  user_id        :integer
#  watchable_id   :integer
#
class Watch < ApplicationRecord
  belongs_to :watchable, polymorphic: true
  belongs_to :user
end
