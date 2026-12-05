# frozen_string_literal: true

# == Schema Information
#
# Table name: ai_division_summaries
#
#  id            :bigint           not null, primary key
#  description   :text(16777215)
#  error         :text(65535)
#  model         :string(255)      not null
#  raw_response  :text(65535)
#  system_prompt :text(16777215)
#  title         :text(65535)
#  user_prompt   :text(16777215)
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  division_id   :integer          not null
#  ingest_id     :integer
#
# Indexes
#
#  index_ai_division_summaries_on_division_id            (division_id)
#  index_ai_division_summaries_on_division_id_and_model  (division_id,model) UNIQUE
#  index_ai_division_summaries_on_ingest_id              (ingest_id)
#

# Records what one AI model wrote as a plain-language title and description for a Division -
# a draft for a human to review via the existing WikiMotion edit form, not a real summary.
# There is one row per division and model, so a new draft from the same model replaces the old.
class AiDivisionSummary < ApplicationRecord
  belongs_to :division
  # The upload this draft arrived in, when it was written elsewhere rather than by the pipeline here.
  belongs_to :ingest, optional: true

  validates :model, presence: true
end
