variable "aws_region" {
  description = "AWS deployment region (must match Phase 1-3)."
  type        = string
  default     = "us-east-1"
}

variable "allowed_account_ids" {
  description = "Allowed AWS account IDs to guard against accidental deployment to the wrong account."
  type        = list(string)
  default     = ["361769595099"]
}

variable "alb_name" {
  description = "Application Load Balancer name created in Phase 1."
  type        = string
  default     = "enpm818n-team3-alb"
}

variable "asg_name" {
  description = "Auto Scaling Group name created in Phase 1."
  type        = string
  default     = "enpm818n-team3-storefront-asg"
}

variable "rds_instance_id" {
  description = "RDS MySQL DB instance identifier created in Phase 1."
  type        = string
  default     = "enpm818n-team3-mysql"
}

variable "waf_web_acl_name" {
  description = "Regional AWS WAFv2 Web ACL name created in Phase 2."
  type        = string
  default     = "enpm818n-team3-waf"
}

variable "phase1_alarm_names" {
  description = "Existing Phase 1 CloudWatch Alarm names to display in the Dashboard alarm status widget."
  type        = list(string)
  default = [
    "enpm818n-cpu-team3-high",
    "enpm818n-custom-team3-requests-high",
    "enpm818n-custom-team3-demand-low",
  ]
}

variable "extra_alarm_arns" {
  description = "Additional CloudWatch Alarm ARNs to include once Phase 3 is merged (e.g., enpm818n-latency and enpm818n-errorrates)."
  type        = list(string)
  default     = []
}

variable "monthly_budget_usd" {
  description = "Monthly AWS spending limit in USD."
  type        = string
  default     = "50"
}

variable "alert_emails" {
  description = "List of team email addresses for AWS Budgets alert notifications."
  type        = list(string)
}
