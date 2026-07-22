class CreateIngestRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :ingest_runs do |t|
      t.string :source_file_id, null: false
      t.datetime :source_file_modified_at, null: false
      t.datetime :started_at, null: false, default: -> { 'CURRENT_TIMESTAMP' }
      t.datetime :completed_at
      t.string :status, null: false, default: 'running'
      t.jsonb :summary_json
      t.text :error_message

      t.timestamps
    end
    add_index :ingest_runs, [:source_file_id, :source_file_modified_at]
  end
end
