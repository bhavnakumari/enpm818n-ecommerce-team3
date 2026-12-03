#!/usr/bin/env bash
set -euo pipefail

# === Usage ===
# ./export_cost_report.sh [START_DATE] [END_DATE]
# Note: AWS Cost Explorer END_DATE is exclusive.
# Defaults to the last 30 days through tomorrow (UTC).

if [ -n "${1:-}" ] && [ -n "${2:-}" ]; then
  START_DATE="$1"
  END_DATE="$2"
elif command -v python3 >/dev/null 2>&1; then
  START_DATE=$(python3 -c 'from datetime import date, timedelta; print((date.today() - timedelta(days=30)).isoformat())')
  END_DATE=$(python3 -c 'from datetime import date, timedelta; print((date.today() + timedelta(days=1)).isoformat())')
else
  START_DATE="${1:-2026-11-01}"
  END_DATE="${2:-2026-12-04}"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PHASE4_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${PHASE4_DIR}/outputs/cost_explorer"
mkdir -p "${OUT_DIR}"

# Exclude Credit and Refund records so actual UnblendedCost per service is visible
FILTER_JSON='{"Not":{"Dimensions":{"Key":"RECORD_TYPE","Values":["Credit","Refund"]}}}'

echo "[1/4] Fetching daily cost breakdown by AWS Service (${START_DATE} to ${END_DATE})..."
aws ce get-cost-and-usage \
  --region us-east-1 \
  --time-period "Start=${START_DATE},End=${END_DATE}" \
  --granularity DAILY \
  --metrics UnblendedCost \
  --group-by Type=DIMENSION,Key=SERVICE \
  --filter "${FILTER_JSON}" \
  > "${OUT_DIR}/daily_cost_by_service.json"

echo "[2/4] Fetching monthly total cost (no GroupBy so Total field is populated)..."
aws ce get-cost-and-usage \
  --region us-east-1 \
  --time-period "Start=${START_DATE},End=${END_DATE}" \
  --granularity MONTHLY \
  --metrics UnblendedCost \
  --filter "${FILTER_JSON}" \
  > "${OUT_DIR}/monthly_total_cost.json"

echo "[3/4] Fetching Compute Savings Plans purchase recommendations (1-Year, No Upfront)..."
aws ce get-savings-plans-purchase-recommendation \
  --region us-east-1 \
  --savings-plans-type COMPUTE_SP \
  --term-in-years ONE_YEAR \
  --payment-option NO_UPFRONT \
  --lookback-period-in-days THIRTY_DAYS \
  > "${OUT_DIR}/sp_recommendations.json" || echo "[WARN] Insufficient usage history for automated Savings Plans recommendations."

echo "[4/4] Fetching RDS Reserved Instance purchase recommendations (1-Year, No Upfront)..."
aws ce get-reservation-purchase-recommendation \
  --region us-east-1 \
  --service "Amazon Relational Database Service" \
  --term-in-years ONE_YEAR \
  --payment-option NO_UPFRONT \
  --lookback-period-in-days THIRTY_DAYS \
  > "${OUT_DIR}/rds_ri_recommendations.json" || echo "[WARN] Insufficient usage history for automated RDS RI recommendations."

echo "[DONE] Cost Explorer JSON exports written to ${OUT_DIR}/"
