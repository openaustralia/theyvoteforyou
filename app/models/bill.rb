# frozen_string_literal: true

# == Schema Information
#
# Table name: bills
#
#  id          :bigint           not null, primary key
#  title       :text(65535)
#  url         :text(65535)
#  created_at  :datetime
#  updated_at  :datetime
#  official_id :string(255)
#
class Bill < ApplicationRecord
  has_and_belongs_to_many :divisions
end
