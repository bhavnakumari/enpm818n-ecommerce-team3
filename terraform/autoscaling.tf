resource "aws_autoscaling_group" "app" {
  name                      = "enpm818n-team3-storefront-asg"
  min_size                  = 1
  desired_capacity          = 1
  max_size                  = 3
  health_check_type         = "ELB"
  health_check_grace_period = 180
  metrics_granularity       = "1Minute"

  enabled_metrics = [
    "GroupDesiredCapacity",
    "GroupInServiceInstances",
    "GroupMinSize",
    "GroupMaxSize",
  ]

  vpc_zone_identifier = [
    aws_subnet.project["private-a"].id,
    aws_subnet.project["private-b"].id,
  ]

  target_group_arns = [aws_lb_target_group.app.arn]

  launch_template {
    id      = aws_launch_template.app.id
    version = tostring(aws_launch_template.app.latest_version)
  }

  lifecycle {
    ignore_changes = [desired_capacity]
  }

  depends_on = [
    aws_iam_role_policy.app_db_secret,
    aws_lb_listener.http,
    aws_vpc_endpoint.secretsmanager,
    aws_vpc_security_group_ingress_rule.secrets_from_app,
    aws_vpc_security_group_egress_rule.app_to_secrets,
  ]
}