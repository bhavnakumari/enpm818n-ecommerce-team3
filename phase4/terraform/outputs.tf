output "cloudwatch_dashboard_name" {
  description = "CloudWatch Dashboard name."
  value       = aws_cloudwatch_dashboard.enpm818n_monitoring.dashboard_name
}

output "cloudwatch_dashboard_url" {
  description = "AWS Console URL for the Phase 4 CloudWatch Dashboard."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.enpm818n_monitoring.dashboard_name}"
}

output "cloudtrail_arn" {
  description = "ARN of the Phase 4 CloudTrail trail."
  value       = aws_cloudtrail.enpm818n_trail.arn
}

output "cloudtrail_s3_bucket" {
  description = "S3 bucket storing encrypted CloudTrail audit logs."
  value       = aws_s3_bucket.cloudtrail_logs.id
}

output "budget_name" {
  description = "AWS Budget name."
  value       = aws_budgets_budget.enpm818n_monthly.name
}

output "discovered_alb_dns_name" {
  description = "DNS name of the existing ALB discovered via data source."
  value       = data.aws_lb.app.dns_name
}

output "discovered_asg_name" {
  description = "Name of the existing Auto Scaling Group discovered via data source."
  value       = data.aws_autoscaling_group.app.name
}

output "discovered_rds_endpoint" {
  description = "Private endpoint address of the existing RDS MySQL instance."
  value       = data.aws_db_instance.app.address
}
