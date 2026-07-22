require 'google/apis/drive_v3'
require 'googleauth'
require 'base64'
require 'stringio'

class GoogleDriveDownloader
  attr_reader :folder_id

  def initialize(folder_id = ENV['GOOGLE_DRIVE_FOLDER_ID'])
    @folder_id = folder_id
  end

  def drive_service
    @drive_service ||= begin
      service = Google::Apis::DriveV3::DriveService.new
      
      # Authenticate using service account JSON (base64-encoded)
      encoded_json = ENV['GOOGLE_SERVICE_ACCOUNT_JSON']
      if encoded_json.blank?
        raise "Missing GOOGLE_SERVICE_ACCOUNT_JSON environment variable"
      end

      json_creds = Base64.decode64(encoded_json)
      # Auto-correct any corrupted/escaped newlines due to copy-paste (e.g. \M instead of \nM)
      json_creds = json_creds.gsub(/\\([^n\/])/, '\\n\1')
      creds_io = StringIO.new(json_creds)
      
      service.authorization = Google::Auth::ServiceAccountCredentials.make_creds(
        json_key_io: creds_io,
        scope: Google::Apis::DriveV3::AUTH_DRIVE_READONLY
      )
      service
    end
  end

  # Returns the newest CSV file in the folder: [file_id, file_name, modified_time]
  def get_newest_csv_metadata
    if folder_id.blank?
      raise "Missing GOOGLE_DRIVE_FOLDER_ID folder ID"
    end

    # Query for files in the parent folder, matching text/csv type and not trashed
    q_str = "'#{folder_id}' in parents and mimeType = 'text/csv' and trashed = false"
    
    response = drive_service.list_files(
      q: q_str,
      fields: 'files(id, name, modifiedTime, size)',
      order_by: 'modifiedTime desc',
      page_size: 10 # We only need the latest, but fetch a few just in case
    )

    files = response.files || []
    # Filter for files that look like Oracle's Elixir match data if needed (usually .csv)
    # The first one is the newest because of order_by: 'modifiedTime desc'
    files.first
  end

  # Downloads the file to a local destination path
  def download_file(file_id, dest_path)
    # Make sure parent directory exists
    FileUtils.mkdir_p(File.dirname(dest_path))
    
    drive_service.get_file(
      file_id,
      download_dest: dest_path
    )
    dest_path
  end
end
