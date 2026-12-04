data "aws_caller_identity" "current" {}

locals {
  # Bucket names are global; the account ID keeps this one unique.
  bucket_name = "${var.name_prefix}-static-${data.aws_caller_identity.current.account_id}"

  mime_types = {
    css   = "text/css"
    js    = "application/javascript"
    json  = "application/json"
    html  = "text/html"
    txt   = "text/plain"
    svg   = "image/svg+xml"
    png   = "image/png"
    jpg   = "image/jpeg"
    jpeg  = "image/jpeg"
    gif   = "image/gif"
    webp  = "image/webp"
    ico   = "image/x-icon"
    ttf   = "font/ttf"
    woff  = "font/woff"
    woff2 = "font/woff2"
  }

  static_files = var.app_source_dir == "" ? toset([]) : toset(flatten([
    for dir in var.static_dirs : [
      for f in fileset("${var.app_source_dir}/${dir}", "**") : "${dir}/${f}"
      if length(regexall("(^|/)\\.DS_Store$", f)) == 0
    ]
  ]))
}

resource "aws_s3_bucket" "static" {
  bucket        = local.bucket_name
  force_destroy = true # lets the nightly `terraform destroy` remove uploaded objects

  tags = { Name = local.bucket_name }
}

# No public access at all: only CloudFront (via OAC) can read.
resource "aws_s3_bucket_public_access_block" "static" {
  bucket                  = aws_s3_bucket.static.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "static" {
  bucket = aws_s3_bucket.static.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# SSE-S3 (AES-256). SSE-KMS would also need a KMS key policy for CloudFront.
resource "aws_s3_bucket_server_side_encryption_configuration" "static" {
  bucket = aws_s3_bucket.static.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "static" {
  bucket = aws_s3_bucket.static.id
  versioning_configuration {
    status = "Enabled"
  }
}

data "aws_iam_policy_document" "static" {
  statement {
    sid       = "AllowCloudFrontOACRead"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.static.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.cdn.arn]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.static.arn, "${aws_s3_bucket.static.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "static" {
  bucket     = aws_s3_bucket.static.id
  policy     = data.aws_iam_policy_document.static.json
  depends_on = [aws_s3_bucket_public_access_block.static]
}

# Upload the app's static files with correct Content-Type
# (CloudFront only gzips compressible types such as text/css and application/javascript).
resource "aws_s3_object" "static" {
  for_each = local.static_files

  bucket        = aws_s3_bucket.static.id
  key           = each.value
  source        = "${var.app_source_dir}/${each.value}"
  etag          = filemd5("${var.app_source_dir}/${each.value}")
  content_type  = lookup(local.mime_types, lower(regex("[^.]*$", each.value)), "application/octet-stream")
  cache_control = "public, max-age=${var.static_max_age_seconds}"
}
