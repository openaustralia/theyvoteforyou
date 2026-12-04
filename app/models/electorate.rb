# frozen_string_literal: true

# == Schema Information
#
# Table name: electorates
#
#  id         :bigint           not null, primary key
#  from_date  :date             default(Mon, 01 Jan 1000), not null
#  house      :string(255)      default("commons"), not null
#  main_name  :boolean          not null
#  name       :string(100)      not null
#  to_date    :date             default(Fri, 31 Dec 9999), not null
#  created_at :datetime
#  updated_at :datetime
#
# Indexes
#
#  cons_id    (id,name)
#  from_date  (from_date)
#  name       (name)
#  to_date    (to_date)
#

# TODO: I think this is completely unused. Remove from schema
class Electorate < ApplicationRecord
end
