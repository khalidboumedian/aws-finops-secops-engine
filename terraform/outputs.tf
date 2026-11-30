output "sns_topic_arn" {
  description = "ARN des SNS-Topics für FinOps- und SecOps-Alarme"
  value       = aws_sns_topic.alerts.arn
}