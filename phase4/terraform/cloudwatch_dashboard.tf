locals {
  dashboard_alarm_arns = concat(
    [
      for alarm_name in var.phase1_alarm_names :
      "arn:aws:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm:${alarm_name}"
    ],
    var.extra_alarm_arns
  )
}

resource "aws_cloudwatch_dashboard" "enpm818n_monitoring" {
  dashboard_name = "enpm818n-team3-monitoring-dashboard"

  dashboard_body = jsonencode({
    start          = "-PT3H"
    periodOverride = "inherit"
    widgets = [
      # === Row 1: Dashboard Header ===
      {
        type   = "text"
        x      = 0
        y      = 0
        width  = 24
        height = 2
        properties = {
          markdown = "# ENPM818N Team 3 E-Commerce — Phase 4 Operational Dashboard\nReal-time monitoring for **Auto Scaling (CPU & Instance Capacity)**, **ALB (Request Count, 5XX Error Rate, Latency)**, **RDS MySQL Performance**, **WAF Protection**, and **System Alarms**."
        }
      },

      # === Row 2: System Alarms Status ===
      {
        type   = "alarm"
        x      = 0
        y      = 2
        width  = 24
        height = 3
        properties = {
          title  = "System Alarms Status (Phase 1 Scaling Alarms + Optional Phase 3 Alarms)"
          alarms = local.dashboard_alarm_arns
        }
      },

      # === Row 3 Left: EC2 Auto Scaling Group CPU Utilization ===
      {
        type   = "metric"
        x      = 0
        y      = 5
        width  = 12
        height = 6
        properties = {
          title   = "EC2 ASG CPU Utilization (%)"
          region  = var.aws_region
          view    = "timeSeries"
          stacked = false
          stat    = "Average"
          period  = 60
          yAxis = {
            left = { min = 0, max = 100 }
          }
          annotations = {
            horizontal = [
              { label = "Scale-Out Threshold (60%)", value = 60, color = "#d62728" }
            ]
          }
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", data.aws_autoscaling_group.app.name, { label = "Avg CPU ($${AVG}% / Max $${MAX}%)" }]
          ]
        }
      },

      # === Row 3 Right: Auto Scaling Group Capacity ===
      {
        type   = "metric"
        x      = 12
        y      = 5
        width  = 12
        height = 6
        properties = {
          title   = "Auto Scaling Capacity (Desired vs In-Service)"
          region  = var.aws_region
          view    = "timeSeries"
          stacked = false
          stat    = "Average"
          period  = 60
          yAxis = {
            left = { min = 0, max = 4 }
          }
          metrics = [
            ["AWS/AutoScaling", "GroupDesiredCapacity", "AutoScalingGroupName", data.aws_autoscaling_group.app.name, { label = "Desired Capacity" }],
            ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", data.aws_autoscaling_group.app.name, { label = "In-Service Instances" }]
          ]
        }
      },

      # === Row 4 Left: ALB Request Count ===
      {
        type   = "metric"
        x      = 0
        y      = 11
        width  = 12
        height = 6
        properties = {
          title   = "ALB Request Count (per minute)"
          region  = var.aws_region
          view    = "timeSeries"
          stacked = false
          stat    = "Sum"
          period  = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", data.aws_lb.app.arn_suffix, { label = "Total Requests (Sum=$${SUM})" }]
          ]
        }
      },

      # === Row 4 Right: ALB Error Counts & 5XX Error Rate (%) ===
      {
        type   = "metric"
        x      = 12
        y      = 11
        width  = 12
        height = 6
        properties = {
          title   = "ALB Error Counts & 5XX Error Rate (%)"
          region  = var.aws_region
          view    = "timeSeries"
          stacked = false
          period  = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", data.aws_lb.app.arn_suffix, { id = "req", stat = "Sum", visible = false }],
            ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", "LoadBalancer", data.aws_lb.app.arn_suffix, { id = "elb5xx", stat = "Sum", label = "ELB 5XX Count" }],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", data.aws_lb.app.arn_suffix, { id = "tgt5xx", stat = "Sum", label = "Target 5XX Count" }],
            ["AWS/ApplicationELB", "HTTPCode_Target_4XX_Count", "LoadBalancer", data.aws_lb.app.arn_suffix, { id = "tgt4xx", stat = "Sum", label = "Target 4XX Count" }],
            [{ expression = "100 * (FILL(elb5xx,0) + FILL(tgt5xx,0)) / IF(req > 0, req, 1)", label = "5XX Error Rate (%)", id = "errRate", yAxis = "right" }]
          ]
          yAxis = {
            right = { min = 0, label = "Error Rate (%)" }
          }
        }
      },

      # === Row 5 Left: ALB Target Response Time ===
      {
        type   = "metric"
        x      = 0
        y      = 17
        width  = 12
        height = 6
        properties = {
          title  = "ALB Target Response Time (Seconds)"
          region = var.aws_region
          view   = "timeSeries"
          period = 60
          annotations = {
            horizontal = [
              { label = "Latency Threshold (500ms)", value = 0.5, color = "#d62728" }
            ]
          }
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", data.aws_lb.app.arn_suffix, { stat = "Average", label = "Avg Latency" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", data.aws_lb.app.arn_suffix, { stat = "p95", label = "p95 Latency" }]
          ]
        }
      },

      # === Row 5 Right: RDS MySQL Performance ===
      {
        type   = "metric"
        x      = 12
        y      = 17
        width  = 12
        height = 6
        properties = {
          title  = "RDS MySQL Performance (CPU, Connections & Latency)"
          region = var.aws_region
          view   = "timeSeries"
          period = 60
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", data.aws_db_instance.app.db_instance_identifier, { stat = "Average", label = "RDS CPU (%)" }],
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", data.aws_db_instance.app.db_instance_identifier, { stat = "Average", label = "DB Connections" }],
            ["AWS/RDS", "ReadLatency", "DBInstanceIdentifier", data.aws_db_instance.app.db_instance_identifier, { stat = "Average", label = "Read Latency (s)", yAxis = "right" }],
            ["AWS/RDS", "WriteLatency", "DBInstanceIdentifier", data.aws_db_instance.app.db_instance_identifier, { stat = "Average", label = "Write Latency (s)", yAxis = "right" }]
          ]
        }
      },

      # === Row 6: AWS WAFv2 Traffic & Rate-Limit Protection ===
      {
        type   = "metric"
        x      = 0
        y      = 23
        width  = 24
        height = 6
        properties = {
          title   = "AWS WAFv2 Protection (Allowed vs Blocked Requests & Rate Limit)"
          region  = var.aws_region
          view    = "timeSeries"
          stacked = false
          stat    = "Sum"
          period  = 60
          metrics = [
            ["AWS/WAFV2", "AllowedRequests", "WebACL", var.waf_web_acl_name, "Region", var.aws_region, "Rule", "ALL", { label = "WAF Allowed Requests" }],
            ["AWS/WAFV2", "BlockedRequests", "WebACL", var.waf_web_acl_name, "Region", var.aws_region, "Rule", "ALL", { label = "WAF Blocked Requests (All Rules)" }],
            ["AWS/WAFV2", "BlockedRequests", "WebACL", var.waf_web_acl_name, "Region", var.aws_region, "Rule", "enpm818n-custom-rate-limit", { label = "Blocked by Rate Limit (2,000 / 5m)" }]
          ]
        }
      }
    ]
  })
}
