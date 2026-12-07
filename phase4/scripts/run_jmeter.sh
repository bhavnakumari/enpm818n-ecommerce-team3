#!/usr/bin/env bash
set -euo pipefail

# === Usage ===
# ./run_jmeter.sh [MODE] [TARGET_HOST] [THREADS] [RAMPUP_SEC] [DURATION_SEC] [RPM]
#
# Modes:
#   safe  (default): 20 threads, 60s ramp-up, 600s duration, 300 req/min (~1,500 req/5 min).
#                    Stays under WAF enpm818n-custom-rate-limit (2,000 req/5 min per IP)
#                    while reliably breaching enpm818n-custom-team3-requests-high (>60 req/min).
#   burst          : 100 threads, 60s ramp-up, 300s duration, 3000 req/min.
#                    Useful for validating WAF rate-limiting (HTTP 403) or high-concurrency bursts.
#
# Examples:
#   ./run_jmeter.sh safe enpm818n-team3.click
#   ./run_jmeter.sh burst enpm818n-team3.click

MODE="${1:-safe}"
TARGET_HOST="${2:-enpm818n-team3.click}"

case "${MODE}" in
  safe)
    DEFAULT_THREADS=20
    DEFAULT_RAMPUP=60
    DEFAULT_DURATION=600
    DEFAULT_RPM=300
    ;;
  burst)
    DEFAULT_THREADS=100
    DEFAULT_RAMPUP=60
    DEFAULT_DURATION=300
    DEFAULT_RPM=3000
    ;;
  *)
    echo "[ERROR] Unknown mode '${MODE}'. Use 'safe' or 'burst'."
    exit 1
    ;;
esac

THREADS="${3:-${DEFAULT_THREADS}}"
RAMPUP="${4:-${DEFAULT_RAMPUP}}"
DURATION="${5:-${DEFAULT_DURATION}}"
RPM="${6:-${DEFAULT_RPM}}"

if ! command -v jmeter >/dev/null 2>&1; then
  echo "[ERROR] Apache JMeter ('jmeter') was not found in PATH."
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PHASE4_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
OUT_DIR="${PHASE4_DIR}/outputs/jmeter/run_${MODE}_${TIMESTAMP}"

mkdir -p "${OUT_DIR}"

echo "[INFO] Starting JMeter (${MODE} mode) against https://${TARGET_HOST}"
echo "[INFO] Threads=${THREADS}, RampUp=${RAMPUP}s, Duration=${DURATION}s, TargetRPM=${RPM}"

jmeter -n \
  -t "${PHASE4_DIR}/load-testing/enpm818n-load-test.jmx" \
  -Jhost="${TARGET_HOST}" \
  -Jprotocol=https \
  -Jthreads="${THREADS}" \
  -Jrampup="${RAMPUP}" \
  -Jduration="${DURATION}" \
  -Jrpm="${RPM}" \
  -l "${OUT_DIR}/results.jtl" \
  -e -o "${OUT_DIR}/html_report"

echo "[DONE] HTML report generated at: ${OUT_DIR}/html_report/index.html"
