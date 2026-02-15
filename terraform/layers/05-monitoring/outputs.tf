output "sns_topic_arn" {
  description = "SNS topic ARN for alerts"
  value       = module.monitoring.sns_topic_arn
}

output "alert_email" {
  description = "Configured alert email"
  value       = var.alert_email
}
