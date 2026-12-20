# frozen_string_literal: true

# == Schema Information
#
# Table name: ingests
#
#  id                :bigint           not null, primary key
#  error             :text(65535)
#  file_path         :string(255)
#  kind              :string(255)      not null
#  original_filename :string(255)
#  processed_at      :datetime
#  records_saved     :integer          default(0), not null
#  status            :string(255)      default("queued"), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  user_id           :integer
#
# Indexes
#
#  index_ingests_on_kind_and_status  (kind,status)
#  index_ingests_on_user_id          (user_id)
#

# A file an admin has uploaded for us to process in the background, so a large file doesn't hold up
# the request. The file waits on disk under Rails.configuration.x.ingest_root, one folder per
# row, until ProcessIngestJob has read it and saved its drafts. Nothing is published: an ingest only
# creates drafts for a human to review.
#
# `kind` says what the file holds. Only "division-summary" exists so far (DivisionSummaryIngest);
# the column is there so other kinds can be added later.
class Ingest < ApplicationRecord
  # `type` is a column name Rails reserves for single table inheritance, and we use it as a plain
  # string here. Ingests use `kind` for that reason.
  KINDS = %w[division-summary].freeze

  belongs_to :user, optional: true
  has_many :ai_division_summaries, dependent: :nullify

  enum :status, { queued: "queued", processing: "processing", done: "done", failed: "failed" }, default: :queued

  validates :kind, inclusion: { in: KINDS }

  # Saves the uploaded file, then queues the job that reads it. The file is written after the row
  # so its folder can be named by the row's id, and the job is queued last so it never runs
  # before the file is there.
  def self.queue!(kind:, user:, upload:)
    ingest = transaction do
      row = create!(kind: kind, user: user, original_filename: File.basename(upload.original_filename))
      row.store!(upload)
      row
    end
    ProcessIngestJob.perform_later(ingest)
    ingest
  end

  # A failed ingest can be run again from the file kept on disk, for when the cause was outside the
  # zip, for example a division it names hadn't been loaded yet. A zip that is itself wrong needs
  # uploading again instead.
  def retryable?
    failed? && file_path.present? && File.exist?(file_path)
  end

  def requeue!
    update!(status: :queued, error: nil, processed_at: nil)
    ProcessIngestJob.perform_later(self)
  end

  def store!(upload)
    FileUtils.mkdir_p(folder, mode: 0o775)
    path = folder.join("upload.zip")
    FileUtils.cp(upload.tempfile.path, path)
    update!(file_path: path.to_s)
  end

  # Removes the uploaded zip once its drafts are saved, so uploads don't pile up on disk. The row stays
  # as the record of what happened.
  def discard_upload!
    FileUtils.rm_rf(folder)
    update!(file_path: nil)
  end

  private

  def folder
    Rails.configuration.x.ingest_root.join(id.to_s)
  end
end
