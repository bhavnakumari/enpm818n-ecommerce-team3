#!/usr/bin/env bash
# Phase 3 evidence: run from terraform/phase3-cdn after `terraform apply`.
# Prints the checks the report needs; screenshot or paste the output.
set -u
CF=$(terraform output -raw cloudfront_domain_name)
S3_URL=$(terraform output -raw s3_direct_test_url)
ASSET="/assets/css/bootstrap.css"
echo "CloudFront domain : $CF"
echo "Run at            : $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo

echo "== 1. S3 bucket is private (expect 403) =="
curl -s -o /dev/null -w "HTTP %{http_code}\n" "$S3_URL"
echo

echo "== 2. CloudFront serves the object over HTTPS (expect 200) =="
curl -s -o /dev/null -w "HTTP %{http_code}  content-type: %{content_type}\n" "https://$CF$ASSET"
echo

echo "== 3. Gzip at the edge (expect content-encoding: gzip) =="
curl -s -D - -o /dev/null -H "Accept-Encoding: gzip" "https://$CF$ASSET" \
  | grep -iE "^(HTTP|content-type|content-encoding|x-cache|age|cache-control|via)"
echo

echo "== 4. Bytes on the wire: uncompressed vs gzip =="
RAW=$(curl -s -o /dev/null -w "%{size_download}" -H "Accept-Encoding: identity" "https://$CF$ASSET")
GZ=$(curl -s -o /dev/null -w "%{size_download}" -H "Accept-Encoding: gzip" "https://$CF$ASSET")
echo "uncompressed: $RAW bytes"
echo "gzip        : $GZ bytes"
awk -v r="$RAW" -v g="$GZ" 'BEGIN{ if (r>0) printf "reduction   : %.1f%%\n", (1-g/r)*100 }'
echo

echo "== 5. Edge cache: second request should be a Hit =="
for i in 1 2 3; do
  curl -s -D - -o /dev/null -H "Accept-Encoding: gzip" "https://$CF$ASSET" | grep -i "^x-cache" | tr -d '\r'
done
echo

echo "== 6. Response time, 5 requests (time_total, seconds) =="
for i in 1 2 3 4 5; do
  curl -s -o /dev/null -H "Accept-Encoding: gzip" -w "%{time_total}\n" "https://$CF$ASSET"
done
echo

if curl -s -o /dev/null -w "%{http_code}" "https://$CF/index.php" | grep -q 200; then
  echo "== 7. Storefront through CloudFront (ALB origin enabled) =="
  curl -s -D - -o /dev/null "https://$CF/index.php" | grep -iE "^(HTTP|x-cache|content-type)"
  echo "Product image via S3 behavior:"
  curl -s -D - -o /dev/null "https://$CF/admin/product_images/lap1.png" | grep -iE "^(HTTP|x-cache|content-type)"
else
  echo "== 7. skipped: /index.php not served by CloudFront (S3-only mode) =="
fi
