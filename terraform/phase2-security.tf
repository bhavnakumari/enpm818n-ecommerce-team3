
resource "aws_wafv2_web_acl" "project" {
  name        = "enpm818n-team3-waf"
  description = "WAF protection for the Team 3 ecommerce application"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  # Custom rate limit: 2,000 requests per IP over 5 minutes.
  rule {
    name     = "enpm818n-custom-rate-limit"
    priority = 0

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit                 = 2000
        aggregate_key_type    = "IP"
        evaluation_window_sec = 300
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "enpm818n-custom-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  # Custom SQL injection protection.
  rule {
    name     = "enpm818n-custom-sqli"
    priority = 1

    action {
      block {}
    }

    statement {
      sqli_match_statement {
        field_to_match {
          query_string {}
        }

        text_transformation {
          priority = 0
          type     = "URL_DECODE"
        }

        sensitivity_level = "LOW"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "enpm818n-custom-sqli"
      sampled_requests_enabled   = true
    }
  }

  # Custom XSS protection.
  rule {
    name     = "enpm818n-custom-xss"
    priority = 2

    action {
      block {}
    }

    statement {
      xss_match_statement {
        field_to_match {
          query_string {}
        }

        text_transformation {
          priority = 0
          type     = "HTML_ENTITY_DECODE"
        }

        text_transformation {
          priority = 1
          type     = "URL_DECODE"
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "enpm818n-custom-xss"
      sampled_requests_enabled   = true
    }
  }

  # AWS Common Rule Set. Count body-size violations rather than blocking them.
  rule {
    name     = "AWS-AWSManagedRulesCommonRuleSet"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"

        rule_action_override {
          name = "SizeRestrictions_BODY"

          action_to_use {
            count {}
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesCommonRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # AWS SQL injection managed rule set.
  rule {
    name     = "AWS-AWSManagedRulesSQLiRuleSet"
    priority = 4

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesSQLiRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesSQLiRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # AWS known-bad-inputs managed rule set.
  rule {
    name     = "AWS-AWSManagedRulesKnownBadInputsRuleSet"
    priority = 5

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesKnownBadInputsRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # AWS PHP application protection.
  rule {
    name     = "AWS-AWSManagedRulesPHPRuleSet"
    priority = 6

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesPHPRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesPHPRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # AWS IP reputation protection.
  rule {
    name     = "AWS-AWSManagedRulesAmazonIpReputationList"
    priority = 7

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAmazonIpReputationList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesAmazonIpReputationList"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "enpm818n-team3-waf"
    sampled_requests_enabled   = true
  }

  tags = {
    Name = "enpm818n-team3-waf"
  }
}

# Existing WAF CloudWatch log group.
resource "aws_cloudwatch_log_group" "waf" {
  name              = "aws-waf-logs-enpm818n-team3"
  retention_in_days = 14
}

# Send WAF logs to CloudWatch.
resource "aws_wafv2_web_acl_logging_configuration" "project" {
  resource_arn            = aws_wafv2_web_acl.project.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]
}

# Associate the WAF with the application load balancer.
resource "aws_wafv2_web_acl_association" "project" {
  resource_arn = aws_lb.app.arn
  web_acl_arn  = aws_wafv2_web_acl.project.arn
}


# Existing public hosted zone.
data "aws_route53_zone" "project" {
  zone_id = "Z05563792AEFANXRJ5ESM"
}

# Root domain points to the application load balancer.
resource "aws_route53_record" "root" {
  zone_id = data.aws_route53_zone.project.zone_id
  name    = "enpm818n-team3.click"
  type    = "A"

  alias {
    name                   = "dualstack.enpm818n-team3-alb-2147059164.us-east-1.elb.amazonaws.com"
    zone_id                = "Z35SXDOTRQ7X7K"
    evaluate_target_health = true
  }
}

# WWW subdomain points to the application load balancer.
resource "aws_route53_record" "www" {
  zone_id = data.aws_route53_zone.project.zone_id
  name    = "www.enpm818n-team3.click"
  type    = "A"

  alias {
    name                   = "dualstack.enpm818n-team3-alb-2147059164.us-east-1.elb.amazonaws.com"
    zone_id                = "Z35SXDOTRQ7X7K"
    evaluate_target_health = true
  }
}

# ACM DNS validation record for the root domain.
resource "aws_route53_record" "acm_validation_root" {
  zone_id = data.aws_route53_zone.project.zone_id
  name    = "_a29ffaf90287b0ed69f800f87e290ff2.enpm818n-team3.click"
  type    = "CNAME"
  ttl     = 300
  records = [
    "_2bc9c690bb19b96399f8ec512532b034.wzccmgtwzk.acm-validations.aws."
  ]
}

# ACM DNS validation record for the WWW subdomain.
resource "aws_route53_record" "acm_validation_www" {
  zone_id = data.aws_route53_zone.project.zone_id
  name    = "_8c6ffa1a6186a4a61a3e92ebac923f26.www.enpm818n-team3.click"
  type    = "CNAME"
  ttl     = 300
  records = [
    "_5a9258588c2eaca9ec5c949db90f0869.wzccmgtwzk.acm-validations.aws."
  ]
}
