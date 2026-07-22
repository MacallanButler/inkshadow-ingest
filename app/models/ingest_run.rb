class IngestRun < ApplicationRecord
  # Mapped to ingest_runs table, which is created by migration.

  validates :source_file_id, presence: true
  validates :source_file_modified_at, presence: true
  validates :status, presence: true, inclusion: { in: %w[running completed failed] }
end
