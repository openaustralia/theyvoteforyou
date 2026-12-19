# frozen_string_literal: true

# Added by the annotaterb gem, so db:migrate updates the schema comments in app/models.
# Settings are in .annotaterb.yml. Set ANNOTATERB_SKIP_ON_DB_TASKS to anything to skip.
if Rails.env.development? && ENV["ANNOTATERB_SKIP_ON_DB_TASKS"].nil?
  require "annotate_rb"

  AnnotateRb::Core.load_rake_tasks
end
