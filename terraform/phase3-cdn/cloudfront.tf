locals {
  s3_origin_id  = "s3-static-origin"
  alb_origin_id = "alb-app-origin"

  # Paths served from S3 when the ALB is the default origin. They match the
  # relative URLs the PHP pages already use, so no application change is needed.
  static_path_patterns = tolist(["/assets/*", "/admin/product_images/*"])

  use_custom_cert = var.acm_certificate_arn != ""
}

# ---------- Read-only lookups of Phase 1 / AWS managed objects ----------

data "aws_lb" "app" {
  count = var.enable_alb_origin ? 1 : 0
  name  = var.alb_name
}

data "aws_cloudfront_cache_policy" "caching_disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

data "aws_ec2_managed_prefix_list" "cloudfront_origin_facing" {
  count = var.enable_alb_origin && var.create_alb_ingress_rule ? 1 : 0
  name  = "com.amazonaws.global.cloudfront.origin-facing"
}

# ---------- Origin access control (S3 stays private) ----------

resource "aws_cloudfront_origin_access_control" "s3" {
  name                              = "${var.name_prefix}-s3-oac"
  description                       = "CloudFront to S3 static bucket (SigV4)"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ---------- Cache policy for static assets: long TTL + gzip/brotli ----------

resource "aws_cloudfront_cache_policy" "static" {
  name        = "${var.name_prefix}-static-cache"
  comment     = "Static assets: 1 day default TTL, cache key ignores cookies/headers/query, gzip + brotli enabled"
  min_ttl     = 0
  default_ttl = var.static_max_age_seconds
  max_ttl     = 31536000

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true

    cookies_config {
      cookie_behavior = "none"
    }
    headers_config {
      header_behavior = "none"
    }
    query_strings_config {
      query_string_behavior = "none"
    }
  }
}

# ---------- Distribution ----------

resource "aws_cloudfront_distribution" "cdn" {
  enabled         = true
  comment         = "${var.name_prefix} storefront CDN (Phase 3)"
  is_ipv6_enabled = true
  http_version    = "http2and3"
  price_class     = var.price_class
  aliases         = var.aliases

  origin {
    origin_id                = local.s3_origin_id
    domain_name              = aws_s3_bucket.static.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.s3.id
  }

  dynamic "origin" {
    for_each = var.enable_alb_origin ? [1] : []
    content {
      origin_id   = local.alb_origin_id
      domain_name = var.alb_origin_domain != "" ? var.alb_origin_domain : data.aws_lb.app[0].dns_name

      custom_origin_config {
        http_port              = 80
        https_port             = 443
        origin_protocol_policy = var.alb_origin_protocol
        origin_ssl_protocols   = ["TLSv1.2"]
      }
    }
  }

  # Default behavior: the ALB (dynamic PHP, never cached) when enabled, otherwise S3.
  default_cache_behavior {
    target_origin_id       = var.enable_alb_origin ? local.alb_origin_id : local.s3_origin_id
    viewer_protocol_policy = "redirect-to-https"
    compress               = true

    allowed_methods = var.enable_alb_origin ? tolist(["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]) : tolist(["GET", "HEAD", "OPTIONS"])
    cached_methods  = ["GET", "HEAD"]

    cache_policy_id          = var.enable_alb_origin ? data.aws_cloudfront_cache_policy.caching_disabled.id : aws_cloudfront_cache_policy.static.id
    origin_request_policy_id = var.enable_alb_origin ? data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id : null
  }

  # Static paths always go to S3 with the long-TTL, compressed cache policy.
  dynamic "ordered_cache_behavior" {
    for_each = var.enable_alb_origin ? local.static_path_patterns : tolist([])
    content {
      path_pattern           = ordered_cache_behavior.value
      target_origin_id       = local.s3_origin_id
      viewer_protocol_policy = "redirect-to-https"
      compress               = true
      allowed_methods        = ["GET", "HEAD", "OPTIONS"]
      cached_methods         = ["GET", "HEAD"]
      cache_policy_id        = aws_cloudfront_cache_policy.static.id
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = !local.use_custom_cert
    acm_certificate_arn            = local.use_custom_cert ? var.acm_certificate_arn : null
    ssl_support_method             = local.use_custom_cert ? "sni-only" : null
    minimum_protocol_version       = local.use_custom_cert ? "TLSv1.2_2021" : "TLSv1"
  }

  tags = { Name = "enpm818n-cloudfront" }
}

# ---------- Let CloudFront reach the ALB (only when the ALB is an origin) ----------

resource "aws_vpc_security_group_ingress_rule" "alb_from_cloudfront" {
  count = var.enable_alb_origin && var.create_alb_ingress_rule ? 1 : 0

  security_group_id = tolist(data.aws_lb.app[0].security_groups)[0]
  description       = "CloudFront origin-facing edges to ALB"
  ip_protocol       = "tcp"
  from_port         = var.alb_origin_protocol == "https-only" ? 443 : 80
  to_port           = var.alb_origin_protocol == "https-only" ? 443 : 80
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront_origin_facing[0].id

  tags = { Name = "enpm818n-team3-alb-from-cloudfront" }
}
