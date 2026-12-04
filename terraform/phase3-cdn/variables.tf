variable "region" {
  description = "Region of the Phase 1 stack. Keep us-east-1 (CloudFront ACM certs must be in us-east-1)."
  type        = string
  default     = "us-east-1"
}

variable "owner" {
  description = "Team member who owns this stack (tag only)."
  type        = string
  default     = "tameem"
}

variable "name_prefix" {
  description = "Prefix required by the course naming convention."
  type        = string
  default     = "enpm818n-team3"
}

# ---------- Static content ----------

variable "app_source_dir" {
  description = "Local path to a checkout of the e-commerce app (the folder that contains index.php and assets/). Leave empty to create the bucket without uploading files."
  type        = string
  default     = "../../starter-app"
}

variable "static_dirs" {
  description = "App folders uploaded to S3. Object keys keep the same relative path, so ./assets/css/main.css becomes s3://bucket/assets/css/main.css."
  type        = list(string)
  default     = ["assets", "admin/product_images"]
}

variable "static_max_age_seconds" {
  description = "Cache-Control max-age sent with static objects and the default TTL at the edge."
  type        = number
  default     = 86400
}

# ---------- Dynamic origin (ALB) ----------

variable "enable_alb_origin" {
  description = "true = CloudFront becomes the single front door: PHP pages go to the ALB (not cached), static paths go to S3. false = S3-only distribution (enough for the graded Phase 3 items)."
  type        = bool
  default     = false
}

variable "alb_name" {
  description = "Name of the Phase 1 ALB (looked up read-only)."
  type        = string
  default     = "enpm818n-team3-alb"
}

variable "alb_origin_protocol" {
  description = "How CloudFront talks to the ALB. Use http-only while the ALB listens on 80; use https-only only with alb_origin_domain set to the name on the ALB certificate."
  type        = string
  default     = "https-only" # Phase 2 redirects ALB port 80 to 443

  validation {
    condition     = contains(["http-only", "https-only", "match-viewer"], var.alb_origin_protocol)
    error_message = "Must be http-only, https-only or match-viewer."
  }
}

variable "alb_origin_domain" {
  description = "DNS name that points at the ALB and matches its ACM certificate (needed for https-only). Phase 2 created enpm818n-team3.click for this."
  type        = string
  default     = "enpm818n-team3.click"
}

variable "create_alb_ingress_rule" {
  description = "Add an ingress rule to the ALB security group for the CloudFront origin-facing prefix list. Check with the Phase 1 owner first (see README)."
  type        = bool
  default     = true
}

# ---------- Viewer certificate ----------

variable "aliases" {
  description = "Optional custom domain names for the distribution (e.g. shop.example.click)."
  type        = list(string)
  default     = []
}

variable "acm_certificate_arn" {
  description = "Optional ACM certificate ARN in us-east-1 covering var.aliases. Empty = default *.cloudfront.net certificate."
  type        = string
  default     = ""
}

variable "price_class" {
  description = "PriceClass_100 = North America + Europe edges only (cheapest)."
  type        = string
  default     = "PriceClass_100"
}
