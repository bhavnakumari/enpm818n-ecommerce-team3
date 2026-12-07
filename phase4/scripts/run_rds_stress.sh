#!/usr/bin/env bash
set -euo pipefail

# === Run on enpm818n-team3-ami-builder (public subnet with app-sg access to RDS:3306) ===
# Exercises private RDS MySQL 8.4 (enpm818n-team3-mysql / ecommerce_1) over mandatory TLS
# using read-only heavy queries with --no-drop so seeded storefront tables remain intact.
#
# Usage (option 1 - fetch credentials from Secrets Manager / RDS API automatically):
#   ./run_rds_stress.sh
#
# Usage (option 2 - explicit environment variables):
#   export RDS_HOST="enpm818n-team3-mysql.xxxxxxxx.us-east-1.rds.amazonaws.com"
#   export RDS_USER="app_user"
#   export RDS_PASS="your-password"
#   ./run_rds_stress.sh

AWS_REGION="${AWS_REGION:-us-east-1}"
RDS_INSTANCE_ID="${RDS_INSTANCE_ID:-enpm818n-team3-mysql}"
SECRET_ID="${SECRET_ID:-enpm818n-team3-app-db}"
RDS_DB="${RDS_DB:-ecommerce_1}"
CONCURRENCY="${CONCURRENCY:-25}"
ITERATIONS="${ITERATIONS:-200}"
CA_CERT="${CA_CERT:-/etc/ssl/certs/enpm818n-rds-ca.pem}"

# Read-only CPU/sort-intensive query designed to generate measurable load on db.t4g.micro
# even with the clean 4-product seed catalog.
DEFAULT_QUERY="SELECT p1.product_id, SHA2(CONCAT(p1.product_description, p2.product_title, b.brand_title, c.category_title), 512) AS digest FROM products p1 CROSS JOIN products p2 CROSS JOIN brands b CROSS JOIN categories c ORDER BY RAND() LIMIT 50;"
QUERY_SQL="${QUERY_SQL:-${DEFAULT_QUERY}}"

if [ -z "${RDS_HOST:-}" ]; then
  if command -v aws >/dev/null 2>&1; then
    echo "[INFO] Discovering RDS endpoint for ${RDS_INSTANCE_ID}..."
    RDS_HOST=$(aws rds describe-db-instances \
      --region "${AWS_REGION}" \
      --db-instance-identifier "${RDS_INSTANCE_ID}" \
      --query 'DBInstances[0].Endpoint.Address' \
      --output text)
  else
    echo "[ERROR] Please export RDS_HOST=<enpm818n-team3-mysql-endpoint>."
    exit 1
  fi
fi

if [ -z "${RDS_USER:-}" ] || [ -z "${RDS_PASS:-}" ]; then
  if command -v aws >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    echo "[INFO] Loading DB credentials from Secrets Manager (${SECRET_ID})..."
    SECRET_JSON=$(aws secretsmanager get-secret-value \
      --region "${AWS_REGION}" \
      --secret-id "${SECRET_ID}" \
      --query 'SecretString' \
      --output text)
    RDS_USER=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["username"])' "${SECRET_JSON}")
    RDS_PASS=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["password"])' "${SECRET_JSON}")
  else
    echo "[ERROR] Please export RDS_USER and RDS_PASS (or run where AWS CLI + Python 3 can read ${SECRET_ID})."
    exit 1
  fi
fi

if ! command -v mysqlslap >/dev/null 2>&1; then
  echo "[INFO] Installing mysql-client to provide mysqlslap..."
  sudo apt-get update -y && sudo apt-get install -y mysql-client
fi

if [ ! -f "${CA_CERT}" ]; then
  CA_CERT="/tmp/global-bundle.pem"
  if [ ! -f "${CA_CERT}" ]; then
    echo "[INFO] Downloading AWS RDS global SSL CA bundle to ${CA_CERT}..."
    curl -fsSL https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem -o "${CA_CERT}"
  fi
fi

echo "[INFO] Running TLS-verified read-only benchmark against ${RDS_HOST} (db=${RDS_DB}, concurrency=${CONCURRENCY}, iterations=${ITERATIONS})"

mysqlslap \
  --host="${RDS_HOST}" \
  --port=3306 \
  --user="${RDS_USER}" \
  --password="${RDS_PASS}" \
  --ssl-mode=VERIFY_CA \
  --ssl-ca="${CA_CERT}" \
  --concurrency="${CONCURRENCY}" \
  --iterations="${ITERATIONS}" \
  --number-of-queries="$((CONCURRENCY * ITERATIONS))" \
  --create-schema="${RDS_DB}" \
  --no-drop \
  --query="${QUERY_SQL}" \
  --verbose
