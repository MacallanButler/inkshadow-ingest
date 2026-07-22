require "test_helper"
require "minitest/mock"

class DailyIngestJobTest < ActiveJob::TestCase
  setup do
    # Sample file metadata mock
    @mock_file = Minitest::Mock.new
    @mock_file.expect :id, "mock-file-123"
    @mock_file.expect :name, "match_data_2026.csv"
    @mock_file.expect :modified_time, "2026-07-15T12:00:00Z"
    
    # Clean up DB before each test (manually since we aren't using transactional fixtures for external tables)
    PlayerGameStat.delete_all
    Game.delete_all
    Player.delete_all
    Team.delete_all
    Tournament.delete_all
    Patch.delete_all
    IngestRun.delete_all
  end

  test "should skip if file already successfully ingested" do
    # Create an ingest run history record
    IngestRun.create!(
      source_file_id: "mock-file-123",
      source_file_modified_at: Time.parse("2026-07-15T12:00:00Z"),
      status: "completed",
      started_at: 10.minutes.ago,
      completed_at: 5.minutes.ago
    )

    downloader_mock = Minitest::Mock.new
    downloader_mock.expect :get_newest_csv_metadata, @mock_file

    GoogleDriveDownloader.stub :new, downloader_mock do
      # Job should return early and not create another run
      assert_no_difference 'IngestRun.count' do
        DailyIngestJob.perform_now
      end
    end

    downloader_mock.verify
  end

  test "should perform ingestion successfully" do
    # Ensure there is a patch in database for matching date
    # In the mock, the CSV date is 2026-05-01 and patch is 16.01 -> normalized to 26.01
    patch = Patch.create!(version: '26.01', release_date: '2026-04-15')

    downloader_mock = Minitest::Mock.new
    downloader_mock.expect :get_newest_csv_metadata, @mock_file
    
    # Mock download_file to copy our fixture to the destination path
    downloader_mock.expect :download_file, nil do |file_id, dest_path|
      FileUtils.cp(
        Rails.root.join('test', 'fixtures', 'files', 'sample_ingest.csv'),
        dest_path
      )
    end

    # Mock file metadata needs to be expected for log summary inside job
    @mock_file.expect :id, "mock-file-123"
    @mock_file.expect :name, "match_data_2026.csv"

    GoogleDriveDownloader.stub :new, downloader_mock do
      assert_difference 'IngestRun.count', 1 do
        DailyIngestJob.perform_now
      end

      # Verify the created IngestRun
      run = IngestRun.last
      assert_equal 'completed', run.status
      assert_equal 'mock-file-123', run.source_file_id
      assert_not_nil run.summary_json
      
      summary = run.summary_json
      assert_equal 1, summary['tournaments_count']
      assert_equal 2, summary['teams_count']
      assert_equal 4, summary['players_count']
      assert_equal 1, summary['games_count']
      assert_equal 4, summary['stat_rows_count']
      assert_equal 0, summary['skipped_rows_count']
    end

    downloader_mock.verify
  end
end
