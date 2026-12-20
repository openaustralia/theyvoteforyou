# frozen_string_literal: true

# == Schema Information
#
# Table name: offices
#
#  id             :bigint           not null, primary key
#  dept           :string(255)      not null
#  from_date      :date             default(Mon, 01 Jan 1000), not null
#  position       :string(255)      not null
#  responsibility :string(255)      not null
#  to_date        :date             default(Fri, 31 Dec 9999), not null
#  created_at     :datetime
#  updated_at     :datetime
#  person_id      :integer
#
# Indexes
#
#  person  (person_id)
#
class Office < ApplicationRecord
  belongs_to :person
end
