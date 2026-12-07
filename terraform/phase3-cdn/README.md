# Phase 3 – Content Delivery (S3 + CloudFront + Gzip)

Owner: Tameem · Team 3 · ENPM818N · account 361769595099 · us-east-1

This is a **separate Terraform root with its own state**. It reads the Phase 1 ALB (`enpm818n-team3-alb`) as data and never touches the Phase 1/2 state in `terraform/`.

| Rubric item | Built by | Proof |
|---|---|---|
| S3 bucket | `s3.tf` → `enpm818n-team3-static-361769595099` (private, SSE-S3, versioned, TLS-only policy); uploads `starter-app/assets` + `starter-app/admin/product_images` | `verify_phase3.sh` check 1 (direct S3 = 403) |
| CloudFront → S3 | `cloudfront.tf` → distribution tagged `enpm818n-cloudfront`, OAC `enpm818n-team3-s3-oac` | Checks 2 and 5 |
| Gzip | `compress = true` + cache policy `enpm818n-team3-static-cache` (gzip + brotli) | Checks 3 and 4 |

## Run it

```bash
# repo root: terraform/phase3-cdn/ sits next to the Phase 1/2 files
cd terraform/phase3-cdn
export AWS_PROFILE=team3            # SSO profile from `aws configure sso`
aws sso login
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform validate
terraform plan -out p3.plan         # Step A: 27 to add, 0 to change, 0 to destroy
terraform apply p3.plan             # CloudFront: 5–15 min
./verify_phase3.sh | tee phase3_evidence.txt
```

**Stop if `plan` shows anything to change or destroy.**

## Step B (optional): CloudFront in front of the whole storefront

What the team repo shows, and what that means:

| Finding in Phase 1/2 code | Consequence | Handled |
|---|---|---|
| ALB :80 redirects to :443; ACM cert covers `enpm818n-team3.click` | CloudFront must reach the ALB over HTTPS using that name | Defaults: `https-only` + `enpm818n-team3.click` |
| ALB SG rules are separate `aws_vpc_security_group_ingress_rule` resources | Adding a rule from this stack won't be removed by the Phase 1 apply | `create_alb_ingress_rule = true` is safe |
| ALB SG allows only 129.2.89.243 and 72.83.106.251 | Opening 443 to the CloudFront prefix list makes the store reachable by anyone via the CloudFront URL | **Team decision** |
| ALB SG has 3 ingress rules; the CloudFront prefix list counts as ~55 | 58 of the 60-rule default quota | OK; don't add more IP rules |
| WAF rate rule `enpm818n-custom-rate-limit` uses `aggregate_key_type = "IP"` | Behind CloudFront every user looks like a CloudFront edge IP, so 2,000 req/5 min trips for everyone together (Phase 4 load test would block itself) | **Phase 2 owner**: change to `FORWARDED_IP` with header `X-Forwarded-For` (snippet below) |

Phase 2 change for the rate rule (in `terraform/phase2-security.tf`):

```hcl
rate_based_statement {
  limit                 = 2000
  aggregate_key_type    = "FORWARDED_IP"
  evaluation_window_sec = 300
  forwarded_ip_config {
    header_name       = "X-Forwarded-For"
    fallback_behavior = "MATCH"
  }
}
```

Then in `terraform.tfvars` uncomment the Step B block, `terraform plan` (expect 1 to add: the security group rule; 1 to change: the distribution, updated in place), apply, and rerun the script. Check 7 should return the storefront with `x-cache: Miss from cloudfront` for PHP and `Hit` for images.

Behaviors in Step B:

| Path | Origin | Cache policy | Why |
|---|---|---|---|
| `/assets/*`, `/admin/product_images/*` | S3 | `enpm818n-team3-static-cache` (1 day, gzip/br) | Same for every user |
| Default `*` | ALB via `enpm818n-team3.click` | `Managed-CachingDisabled` + `AllViewerExceptHostHeader` | PHP pages use session cookies, carts and POST; caching would leak one user's cart to another |

No PHP change is needed: pages already use relative paths (`./assets/...`, `./admin/product_images/...`).

## Screenshots for the report

| Fig | Screenshot |
|---|---|
| 3-1 | S3 bucket → Permissions (Block all public access ON, bucket policy with `AWS:SourceArn`) |
| 3-2 | S3 → Objects (`assets/`, `admin/product_images/`) |
| 3-3 | CloudFront → General + Origins (OAC) |
| 3-4 | CloudFront → Policies → `enpm818n-team3-static-cache` (Gzip + Brotli ticked) |
| 3-5 | Terminal: `verify_phase3.sh` output |
| 3-6 | (Step B) Browser DevTools → Network on `https://<cf-domain>/index.php`: `bootstrap.css` with `content-encoding: gzip` and `x-cache: Hit from cloudfront` |

## Cost and teardown

- `terraform destroy` here removes only Phase 3 (bucket objects included via `force_destroy`).
- CloudFront takes 5–15 min to create and to delete; apply 30 min before the demo.
- Expected cost ≈ $0: ~2 MB in S3 and class-scale traffic are inside the CloudFront free tier.
- After changing a file in S3: `aws cloudfront create-invalidation --distribution-id $(terraform output -raw cloudfront_distribution_id) --paths "/assets/*"`.

## Known limitation

Images uploaded later through the admin panel are written to the EC2 disk (`move_uploaded_file`), and the AMI-baked app is not synced to S3. In Step B such new images would 404 from S3. Future fix: upload to S3 from `insert_product.php`/`edit_product.php` using the instance role. Seed products are already in the bucket.
