resource "aws_sns_topic" "pipeline_alerts" {
  name = "yt-pipeline-alert"
}

resource "aws_sns_topic_subscription" "email_alert" {
  topic_arn = aws_sns_topic.pipeline_alerts.arn
  protocol  = "email"
  # Real email set in variables.tf. On apply, AWS sends a confirmation
  # email to this address - the subscription stays "PendingConfirmation"
  # until you click the link in it.
  endpoint = var.notification_email
}
