# Phase 4 — Testing, Monitoring, and Cost Optimization Documentation

This document records the Phase 4 integration changes, modifications made to
existing repository files, testing methodology, monitoring/audit verification,
and cost optimization analysis for **ENPM818N Team 3** (AWS Account
`361769595099`, Region `us-east-1`).

---

## 1. Repository Change Scope and Feature Mapping

To avoid conflicts with the team's existing local Terraform state in
`terraform/`, Phase 4 is deployed as an **independent Terraform root module**
under `phase4/terraform/` using read-only AWS data sources, paired with minimal,
disabled-by-default hooks in the root repository.

### 1.1 Modifications to Existing Root Repository Files

| File | Change Type | Exact Modification | Functional Purpose & Rationale |
| :--- | :--- | :--- | :--- |
| `terraform/autoscaling.tf` | Modified | Added `metrics_granularity = "1Minute"` and `enabled_metrics` (`GroupDesiredCapacity`, `GroupInServiceInstances`, `GroupMinSize`, `GroupMaxSize`) to `aws_autoscaling_group.app`. | AWS Auto Scaling does not publish group capacity metrics to CloudWatch by default. Declaring them in Terraform prevents drift from CLI changes and allows the Phase 4 Dashboard to graph instance scaling (`1 -> 2 -> 3 -> 1`). |
| `terraform/phase4-testing-access.tf` | Added (isolated hook file) | Added two disabled-by-default variables — `enable_phase4_bastion_ssh` (`false`) and `phase4_tester_cidrs` (`[]`) — governing temporary `builder-sg -> app-sg` TCP 22 rules and optional tester HTTPS rules on `alb-sg`. | Storefront EC2 instances run in isolated private subnets with no NAT Gateway or SSH key, and `alb-sg` restricts ingress to two fixed IPs. Isolating temporary access toggles here leaves `terraform/security.tf` untouched, costs \$0 (reusing `enpm818n-team3-ami-builder`), turns off cleanly after testing, and preserves flexibility to switch to SSM Session Manager or JMeter-only testing without changing `phase4/`. |
| `terraform/app-launch.tf` | Modified | Added `key_name = var.enable_phase4_bastion_ssh ? aws_key_pair.builder.key_name : null` to `aws_launch_template.app`. | Zero behavioral change while `enable_phase4_bastion_ssh = false`. When temporarily enabled during testing, newly launched storefront instances accept SSH from the builder bastion to execute the pre-installed `stress-ng` binary. |
| `.gitignore` | Modified | Added ignore entries for `phase4/outputs/` and `*.jtl`. | Prevents large JMeter logs, HTML reports, and raw Cost Explorer billing JSON files from being committed to Git. |
| `README.md` | Modified | Appended `## Phase 4 — Testing, monitoring, and cost optimization` summarizing the independent Terraform module, root hooks, scripts, and documentation links. | Keeps top-level project documentation aligned across phases for grading and reproducibility. |

### 1.2 New Phase 4 Files and Capabilities

| File | Functional Purpose | Assignment Requirement |
| :--- | :--- | :--- |
| `phase4/terraform/main.tf` | Configures AWS Provider `~> 6.0` with `allowed_account_ids = ["361769595099"]` and read-only `data` sources (`aws_lb`, `aws_autoscaling_group`, `aws_db_instance`) to auto-discover Team 3 Phase 1–2 infrastructure. | Reproducible IaC & resource naming (`enpm818n-`) |
| `phase4/terraform/variables.tf` | Defaults to Team 3 resource names (`enpm818n-team3-*`), auto-includes the three existing Phase 1 CloudWatch Alarms, and exposes `extra_alarm_arns` for Phase 3 alarms (`latency`, `errorrates`) once merged. | Modular cross-phase integration |
| `phase4/terraform/cloudwatch_dashboard.tf` | Provisions `enpm818n-team3-monitoring-dashboard` tracking System Alarms, EC2 CPU (with 60% threshold line), ASG Capacity, ALB Request Count, ALB 4XX/5XX & 5XX Error Rate (Metric Math), ALB Response Time (with 500ms line), RDS MySQL metrics, and WAFv2 Allowed/Blocked/Rate-Limited requests. | CloudWatch Dashboard (CPU, error rates, request counts, RDS) |
| `phase4/terraform/cloudtrail.tf` | Provisions multi-region `enpm818n-team3-cloudtrail` (management events only, log file validation enabled) writing to a private, AES256-encrypted S3 bucket (`enpm818n-team3-cloudtrail-logs-361769595099`) with 30-day lifecycle expiration and `aws:SourceArn` bucket policy protection. | AWS CloudTrail security event logging |
| `phase4/terraform/budgets.tf` | Provisions `enpm818n-team3-monthly-budget` with email notifications at `> 80%` actual spend and `> 100%` forecasted spend. | AWS Budgets cost control |
| `phase4/terraform/outputs.tf` & `terraform.tfvars.example` | Outputs Dashboard Console URL, CloudTrail ARN/bucket, Budget name, and discovered endpoints; supplies a safe non-secret variable template. | Operational handoff & reproducibility |
| `phase4/load-testing/enpm818n-load-test.jmx` & `phase4/scripts/run_jmeter.sh` | Non-GUI Apache JMeter test targeting live PHP routes (`/index.php`, `/products.php`, `/product_details.php?product_id=1`, `/search_product.php?search_data=Laptop&search_data_btn=Search`) with browser headers and `ConstantThroughputTimer`. Offers `safe` mode (~300 req/min, staying under the 2,000 req/5 min WAF rate limit while breaching the 60 req/min ASG scale-out alarm) and `burst` mode. | Apache JMeter load testing & Auto Scaling verification |
| `phase4/scripts/run_cpu_stress.sh` | Runs pre-installed `stress-ng` at 85% CPU load for `900s` (15 minutes) so at least two full 300-second evaluation periods of `enpm818n-cpu-team3-high` (>60%) are breached without failing ALB `/health.php` checks. | Custom AMI `stress-ng` & CPU Auto Scaling verification |
| `phase4/scripts/run_rds_stress.sh` | Executes `mysqlslap` from `enpm818n-team3-ami-builder` against `enpm818n-team3-mysql` (`ecommerce_1`) over mandatory TLS (`--ssl-mode=VERIFY_CA` with `/etc/ssl/certs/enpm818n-rds-ca.pem`) using read-only cross-join/hash queries and `--no-drop`. Supports Secrets Manager credential lookup (`enpm818n-team3-app-db`). | RDS MySQL performance monitoring under heavy queries |
| `phase4/scripts/verify_monitoring.sh` | Verifies ASG 1-minute metrics, `enpm818n-*` CloudWatch alarm states, CloudTrail logging status, and recent security events (`AuthorizeSecurityGroupIngress`, `RunInstances`, `ConsoleLogin`). | Monitoring & security audit verification |
| `phase4/scripts/export_cost_report.sh` | Queries Cost Explorer excluding `Credit`/`Refund` records to export daily cost by service, monthly totals, Compute Savings Plans recommendations, and RDS Reserved Instance recommendations. | Cost Explorer analysis & optimization recommendations |

---

## 2. Stress Testing Plan & Results Summary

*(Populate the observed metrics and attach screenshots in `docs/phase4/screenshots/` after executing the tests against the live environment.)*

### 2.1 Test Scenarios

| Test | Tool & Origin | Target | Key Parameters | Expected Outcome | Observed Result |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Web Traffic (WAF-Safe)** | Apache JMeter (`run_jmeter.sh safe`) | `https://enpm818n-team3.click` (4 dynamic PHP endpoints) | 20 threads, 60s ramp-up, 600s duration, 300 req/min | 0% HTTP 403/5XX errors; breaches `enpm818n-custom-team3-requests-high` (>60 req/min); ASG scales out and later scales back in | *Pending live run* |
| **Web Traffic (Burst / WAF)** | Apache JMeter (`run_jmeter.sh burst`) | `https://enpm818n-team3.click` | 100 threads, 300s duration, 3000 req/min | Validates WAF `enpm818n-custom-rate-limit` (2,000 req/5 min) blocks abusive single-IP bursts with HTTP 403 | *Pending live run* |
| **EC2 CPU Stress** | `stress-ng` (`run_cpu_stress.sh`) via builder bastion | Private ASG EC2 (`t3.micro`) | 85% load across all vCPUs for 900s (15 min) | Breaches `enpm818n-cpu-team3-high` (>60% for 2 × 300s); triggers `enpm818n-team3-cpu-scale-out`; target remains healthy on `/health.php` | *Pending live run* |
| **RDS Heavy Queries** | `mysqlslap` (`run_rds_stress.sh`) from `ami-builder` | `enpm818n-team3-mysql` (`db.t4g.micro`, Multi-AZ, TLS) | 25 concurrent connections × 200 iterations, read-only cross-join + `SHA2`, `--ssl-mode=VERIFY_CA --no-drop` | Measurable spikes in RDS `CPUUtilization`, `DatabaseConnections`, and `ReadLatency` with zero schema/data loss | *Pending live run* |

---

## 3. Monitoring & Security Audit Verification

1. **CloudWatch Dashboard (`enpm818n-team3-monitoring-dashboard`)**:
   - Consolidates existing Phase 1 scaling alarms (`enpm818n-cpu-team3-high`, `enpm818n-custom-team3-requests-high`, `enpm818n-custom-team3-demand-low`) and supports appending Phase 3 alarms (`extra_alarm_arns`) with zero dashboard redesign.
   - Displays 60-second granularity graphs for EC2 CPU, ASG Desired vs. In-Service instances, ALB RequestCount, ALB 5XX Error Rate (computed via CloudWatch Metric Math), ALB TargetResponseTime (Avg & p95), RDS performance, and WAFv2 Allowed vs. Blocked traffic.
2. **AWS CloudTrail (`enpm818n-team3-cloudtrail`)**:
   - Configured as a multi-region management-events trail with global service events and SHA-256 log file validation enabled (first management-events trail copy is free).
   - Verified via `verify_monitoring.sh` (`get-trail-status` and `lookup-events` for `AuthorizeSecurityGroupIngress`, `RunInstances`, and `ConsoleLogin`).

---

## 4. Cost Analysis and Optimization Recommendations

This section aligns directly with Team 3's **actual deployed architecture** in `us-east-1`:

### 4.1 Cost Breakdown & Usage Insights (Baseline Architecture)

Unlike generic setups that incur ~\$32/month for a NAT Gateway, Team 3's Phase 1–2 design already incorporates two smart cost controls: using **AWS Graviton (`db.t4g.micro`)** for RDS and replacing a NAT Gateway with a **Secrets Manager Interface VPC Endpoint**. The primary ongoing cost drivers in the deployed account are:

| AWS Service | Deployed Resource / Spec | Cost Driver Characteristics |
| :--- | :--- | :--- |
| **Amazon RDS (MySQL 8.4)** | `enpm818n-team3-mysql` (`db.t4g.micro`, **Multi-AZ**, 20 GB gp3 encrypted) | Largest single cost driver because Multi-AZ doubles instance and storage hourly rates (~2× Single-AZ). |
| **Application Load Balancer** | `enpm818n-team3-alb` (internet-facing, HTTPS + HTTP redirect) | Fixed hourly ALB charge plus LCU usage during traffic spikes. |
| **AWS WAFv2** | `enpm818n-team3-waf` (1 Web ACL + 8 custom/managed rules + CloudWatch Logs 14-day retention) | Fixed monthly fee per Web ACL and per rule, plus per-million request inspection fee. |
| **VPC Interface Endpoint** | `enpm818n-team3-secrets-endpoint` (deployed across 2 AZs) | Fixed hourly fee per AZ (~\$0.01/hr × 2 AZs ≈ \$14.60/month) — significantly cheaper than a NAT Gateway (~\$32+/month + data processing), but still a notable fixed item. |
| **Amazon EC2** | ASG `t3.micro` (1 baseline, up to 3 under load) + temporary `enpm818n-team3-ami-builder` (`t3.micro`) | Low hourly compute cost; however, leaving the temporary `ami-builder` running 24×7 adds unnecessary baseline spend. |
| **Route 53, Secrets Manager, CloudWatch, CloudTrail, Budgets** | Hosted Zone (`enpm818n-team3.click`), 2 Secrets, 1 Dashboard, 3+ Alarms, 1st CloudTrail copy, 1 Budget | Low fixed costs (Hosted Zone \$0.50/month, Secrets \$0.40/secret/month; first CloudTrail management trail and alert-only AWS Budget are \$0). |

*(Insert actual Cost Explorer `UnblendedCost` figures from `export_cost_report.sh` and daily stacked bar chart screenshot here after collection.)*

### 4.2 Budget Setup

- **Resource**: `enpm818n-team3-monthly-budget` (managed via `phase4/terraform/budgets.tf`).
- **Threshold**: Monthly cost cap (configurable via `monthly_budget_usd`, default `\$50`), alerting all team members at **80% actual** spend and **100% forecasted** spend.

### 4.3 Optimization Recommendations (Production vs. Development)

1. **Compute Layer — Compute Savings Plans (Baseline) + On-Demand/Spot (Burst)**:
   - Purchase a **1-Year, No Upfront Compute Savings Plan** sized strictly to the **baseline capacity (1 × `t3.micro` running 24×7)** to save ~25–30% while retaining flexibility to migrate to Graviton (`t4g.micro`) or containers later.
   - Keep burst instances (instances #2 and #3 during peak traffic) on **On-Demand** or an **ASG Mixed Instances Policy with Spot** (up to 70–90% savings on burst capacity) instead of over-committing Savings Plans to idle peak capacity.
2. **Database Layer — RDS Reserved Instances or Database Savings Plans**:
   - Compute Savings Plans do **not** cover Amazon RDS. For a 24×7 production storefront on `db.t4g.micro` Multi-AZ, a **1-Year, No Upfront RDS Reserved Instance** (or Database Savings Plan) reduces steady-state database compute cost by ~25–35%.
3. **EC2 Right-Sizing & Graviton Alignment**:
   - RDS already uses Arm64 Graviton (`db.t4g.micro`); migrating the storefront AMI from `t3.micro` (x86) to `t4g.micro` (Graviton) provides ~20% lower compute cost with equal or better price-performance.
4. **Stop/Terminate Temporary Build Resources**:
   - Stop or destroy `enpm818n-team3-ami-builder` whenever AMI builds and Phase 4 RDS/bastion tests are not actively running.
5. **CloudFront Caching (Phase 3 Synergy) & Non-Production Scheduling**:
   - Offloading static assets (`starter-app/assets/`, product images) to CloudFront + S3 reduces ALB LCU charges, EC2 CPU load, and WAF request counts.
   - In development/course environments, parameterizing `multi_az = false` and tearing down idle stacks outside testing windows (`terraform destroy`) cuts total project spend by 60–80%.

---

## 5. Evidence Screenshots Index (`docs/phase4/screenshots/`)

Store live verification screenshots using the same numbered naming convention as
`docs/phase2/screenshots/`:

- `01-phase4-terraform-apply-outputs.png` — `phase4/terraform` apply output (Dashboard, CloudTrail, Budget)
- `02-jmeter-html-dashboard-safe-mode.png` — JMeter HTML summary report (TPS, P95/P99 latency, 0% errors)
- `03-asg-activity-scale-out-and-in.png` — Auto Scaling Group Activity showing `1 -> 2 -> 3` and scale-in
- `04-ec2-stress-ng-execution.png` — `stress-ng` execution output on private storefront EC2
- `05-rds-mysqlslap-tls-benchmark.png` — `mysqlslap` TLS benchmark output from `ami-builder`
- `06-cloudwatch-dashboard-overview.png` — `enpm818n-team3-monitoring-dashboard` full operational view
- `07-cloudwatch-dashboard-rds-and-waf.png` — RDS performance under heavy queries and WAF metrics
- `08-cloudtrail-status-and-bucket.png` — CloudTrail logging enabled + encrypted S3 bucket
- `09-cloudtrail-security-events.png` — CloudTrail Event History / `verify_monitoring.sh` output
- `10-aws-budgets-configuration.png` — `enpm818n-team3-monthly-budget` 80%/100% alert setup
- `11-cost-explorer-daily-by-service.png` — Cost Explorer daily stacked bar chart (excluding Credits)
- `12-cost-optimization-comparison.png` — RI / Savings Plans & architecture cost optimization summary
