output "s3_bucket_name" {
  value = aws_s3_bucket.static.bucket
}

output "s3_direct_test_url" {
  description = "Should return 403: the bucket is private."
  value       = "https://${aws_s3_bucket.static.bucket_regional_domain_name}/assets/css/bootstrap.css"
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.cdn.id
}

output "cloudfront_domain_name" {
  value = aws_cloudfront_distribution.cdn.domain_name
}

output "cloudfront_test_url" {
  value = "https://${aws_cloudfront_distribution.cdn.domain_name}/assets/css/bootstrap.css"
}

output "uploaded_object_count" {
  value = length(aws_s3_object.static)
}
