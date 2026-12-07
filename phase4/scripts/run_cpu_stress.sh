#!/usr/bin/env bash
set -euo pipefail

# === Run on an Ubuntu EC2 instance inside enpm818n-team3-storefront-asg ===
# Validates the pre-installed stress-ng binary (Section 5.3) and triggers
# enpm818n-cpu-team3-high (threshold: >60% for 2 x 300s evaluation periods = 10 min).
# Default duration is 900s (15 min) to span at least two full 5-minute CloudWatch buckets.

CPU_LOAD="${1:-85}"       # Target CPU load % (85% avoids starving Apache /health.php checks)
TIMEOUT_SEC="${2:-900s}"  # Duration >= 900s guarantees 2 consecutive 300s alarm periods

if ! command -v stress-ng >/dev/null 2>&1; then
  echo "[ERROR] stress-ng is not installed in this AMI! Verify custom AMI build requirements."
  exit 1
fi

CPU_CORES=$(nproc)
echo "[INFO] Detected ${CPU_CORES} vCPU(s). Starting ${CPU_LOAD}% CPU stress for ${TIMEOUT_SEC}..."

stress-ng --cpu "${CPU_CORES}" --cpu-load "${CPU_LOAD}" --timeout "${TIMEOUT_SEC}" --metrics-brief
