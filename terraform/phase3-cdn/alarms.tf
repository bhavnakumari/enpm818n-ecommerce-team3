# Phase 3 performance monitoring: latency and 5xx error-rate alarms with SNS email.
# Watches the Phase 1 ALB (read-only lookup); creates only the topic and the alarms.

variable "alert_email" {
  description = "Email address that receives alarm notifications (must confirm the SNS subscription once)."
  type        = string
  default     = "ttahseen@umd.edu"
}

data "aws_lb" "monitored" {
  name = var.alb_name
}

resource "aws_sns_topic" "alerts" {
  name = "enpm818n-team3-alerts"
  tags = { Name = "enpm818n-team3-alerts" }
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Latency > 500 ms (ALB TargetResponseTime is in seconds).
resource "aws_cloudwatch_metric_alarm" "latency" {
  alarm_name          = "enpm818n-latency-alb"
  alarm_description   = "Average ALB target response time above 500 ms for 2 consecutive minutes"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "TargetResponseTime"
  dimensions          = { LoadBalancer = data.aws_lb.monitored.arn_suffix }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = 0.5
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
  tags                = { Name = "enpm818n-latency-alb" }
}

# 5xx error rate > 1 % of requests (ALB-generated + target-generated 5xx).
resource "aws_cloudwatch_metric_alarm" "error_rate" {
  alarm_name          = "enpm818n-errorrates-alb"
  alarm_description   = "5xx responses above 1% of ALB requests for 2 consecutive minutes"
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = 1
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
  tags                = { Name = "enpm818n-errorrates-alb" }

  metric_query {
    id          = "error_rate"
    expression  = "IF(requests > 0, 100 * (FILL(elb5xx, 0) + FILL(target5xx, 0)) / requests, 0)"
    label       = "5xx error rate (%)"
    return_data = true
  }

  metric_query {
    id = "elb5xx"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_ELB_5XX_Count"
      dimensions  = { LoadBalancer = data.aws_lb.monitored.arn_suffix }
      period      = 60
      stat        = "Sum"
    }
  }

  metric_query {
    id = "target5xx"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      dimensions  = { LoadBalancer = data.aws_lb.monitored.arn_suffix }
      period      = 60
      stat        = "Sum"
    }
  }

  metric_query {
    id = "requests"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      dimensions  = { LoadBalancer = data.aws_lb.monitored.arn_suffix }
      period      = 60
      stat        = "Sum"
    }
  }
}

output "alerts_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "alarm_names" {
  value = [aws_cloudwatch_metric_alarm.latency.alarm_name, aws_cloudwatch_metric_alarm.error_rate.alarm_name]
}
