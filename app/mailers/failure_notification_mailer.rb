class FailureNotificationMailer < ApplicationMailer
  default from: ENV.fetch('MAILER_SENDER', 'no-reply@inkshadow-ingest.com')

  def alert_email(error_message:, step:, file_id: nil, file_name: nil)
    @error_message = error_message
    @step = step
    @file_id = file_id
    @file_name = file_name
    @timestamp = Time.current

    recipient = ENV.fetch('MAILER_RECIPIENT', 'admin@inkshadow.com')
    mail(
      to: recipient,
      subject: "[Inkshadow Ingestion ALERT] Ingestion failed at step: #{@step}"
    )
  end
end
