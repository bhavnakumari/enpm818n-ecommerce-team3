#!/usr/bin/env bash
set -euo pipefail

# === Phase 4 Monitoring & Security Audit Verification Helper ===
# Usage: ./verify_monitoring.sh [ASG_NAME] [TRAIL_NAME]

ASG_NAME="${1:-enpm818n-team3-storefront-asg}"
TRAIL_NAME="${2:-enpm818n-team3-cloudtrail}"
AWS_REGION="${AWS_REGION:-us-east-1}"

echo "[1/6] Ensuring Auto Scaling Group 1-minute capacity metrics are enabled (${ASG_NAME})..."
aws autoscaling enable-metrics-collection \
  --region "${AWS_REGION}" \
  --auto-scaling-group-name "${ASG_NAME}" \
  --metrics GroupDesiredCapacity GroupInServiceInstances GroupMinSize GroupMaxSize \
  --granularity 1Minute

echo "[2/6] Checking current CloudWatch Alarm states (prefix: enpm818n-)..."
aws cloudwatch describe-alarms \
  --region "${AWS_REGION}" \
  --alarm-name-prefix "enpm818n-" \
  --query 'MetricAlarms[].{Name:AlarmName,State:StateValue,Metric:MetricName,Threshold:Threshold}' \
  --output table

echo "[3/6] Checking CloudTrail logging status (${TRAIL_NAME})..."
aws cloudtrail get-trail-status \
  --region "${AWS_REGION}" \
  --name "${TRAIL_NAME}" \
  --output table

echo "[4/6] Looking up recent Security Group ingress changes..."
aws cloudtrail lookup-events \
  --region "${AWS_REGION}" \
  --lookup-attributes AttributeKey=EventName,AttributeValue=AuthorizeSecurityGroupIngress \
  --max-results 10 \
  --query 'Events[].{Time:EventTime,User:Username,Event:EventName}' \
  --output table

echo "[5/6] Looking up recent EC2 RunInstances events (Auto Scaling activity)..."
aws cloudtrail lookup-events \
  --region "${AWS_REGION}" \
  --lookup-attributes AttributeKey=EventName,AttributeValue=RunInstances \
  --max-results 10 \
  --query 'Events[].{Time:EventTime,User:Username,Event:EventName}' \
  --output table

echo "[6/6] Looking up recent AWS Console login events..."
aws cloudtrail lookup-events \
  --region "${AWS_REGION}" \
  --lookup-attributes AttributeKey=EventName,AttributeValue=ConsoleLogin \
  --max-results 10 \
  --query 'Events[].{Time:EventTime,User:Username,Event:EventName}' \
  --output table
