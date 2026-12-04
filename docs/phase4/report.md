# Phase 4: Testing, Monitoring, and Cost Optimization

> **Course**: ENPM818N — Cloud Computing (Team 3 Final Project)  
> **AWS Environment**: Account `361769595099` | Region `us-east-1` (US East, N. Virginia)  
> **Execution & Verification Date**: December 3, 2026  
> **Repository Reference**: `enpm818n-ecommerce-team3` (Branch `phase4-testing-monitoring`, `phase4/`, `docs/phase4/`)

---

## 4.1 Phase 4 Objectives and Architecture Integration

Phase 4 validates the scalability, database resilience, operational observability, security auditing, and cost efficiency of the Team 3 e-commerce platform deployed in Phases 1 and 2. All Phase 4 AWS resources adhere strictly to the project naming convention (`enpm818n-team3-*`) and are provisioned as code via Terraform (`hashicorp/aws ~> 6.0`).

Because the core Phase 1–2 infrastructure in `terraform/` uses a shared local Terraform state, Phase 4 was architected as an **independent Terraform root module** (`phase4/terraform/`). Rather than modifying or risking drift in the core state, `phase4/terraform/main.tf` uses read-only AWS data sources to automatically discover the live Application Load Balancer (`enpm818n-team3-alb`), Auto Scaling Group (`enpm818n-team3-storefront-asg`), and private Multi-AZ RDS MySQL 8.4 instance (`enpm818n-team3-mysql`). Only minimal, non-disruptive hooks were introduced in the root repository:

- **`terraform/autoscaling.tf`**: Enables 1-minute Auto Scaling Group capacity metrics (`GroupDesiredCapacity`, `GroupInServiceInstances`, `GroupMinSize`, `GroupMaxSize`) so CloudWatch continuously captures instance scaling transitions.
- **`terraform/phase4-testing-access.tf` & `terraform/app-launch.tf`**: Introduces disabled-by-default toggle variables (`enable_phase4_bastion_ssh = false`, `phase4_tester_cidrs = []`) for temporary zero-cost bastion SSH and load-test HTTPS access, leaving `terraform/security.tf` untouched and ensuring zero live impact when inactive.

Applying `phase4/terraform/` (`main.tf`, `variables.tf`, `cloudwatch_dashboard.tf`, `cloudtrail.tf`, `budgets.tf`, `outputs.tf`) cleanly provisioned 8 AWS resources (`8 added, 0 changed, 0 destroyed`) — see **Appendix Figure A1** (`01-phase4-terraform-apply-outputs.png`).

---

## 4.2 Stress Testing and Auto Scaling Validation

### 4.2.1 Web Traffic Load Testing Methodology (Apache JMeter)

To simulate concurrent storefront traffic without incurring additional AWS cloud costs (as AWS Distributed Load Testing provisions ECS Fargate, API Gateway, and Step Functions), **Apache JMeter 5.6.3** was executed in **Non-GUI CLI mode** using `phase4/load-testing/enpm818n-load-test.jmx` and `phase4/scripts/run_jmeter.sh`.

A key architectural consideration was Phase 2's AWS WAFv2 custom rate-limiting rule (`enpm818n-custom-rate-limit`), which blocks any single IP exceeding **2,000 requests per 5 minutes** with HTTP `403`. To test genuine backend scalability without triggering single-IP DDoS protection, the JMeter test plan incorporates standard browser headers (`User-Agent`, `Accept-Encoding: gzip, deflate, br`) and a `ConstantThroughputTimer` paced at **300 requests/minute** (~1,500 requests per 5 minutes). This rate remains safely beneath the WAF limit while exceeding the Auto Scaling trigger threshold (`enpm818n-custom-team3-requests-high`, >60 requests/minute per target for 2 consecutive periods) by 5×.

The 10-minute test (`2026-12-03 20:03–20:13 EST`, 20 virtual users, 60-second ramp-up) exercised four dynamic PHP + MySQL storefront endpoints: `/index.php`, `/products.php`, `/product_details.php?product_id=1`, and `/search_product.php?search_data=Laptop&search_data_btn=Search`.

### 4.2.2 Storefront Performance Results

| Storefront Endpoint | Samples | Failures | Error % | Average (ms) | Median (ms) | 95th Pct (ms) | 99th Pct (ms) | Throughput (TPS) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Total (All Requests)** | **2,992** | **0** | **0.00%** | **96.07** | **22.00** | **214.00** | **905.55** | **4.99** |
| `GET /index.php` | 757 | 0 | 0.00% | 167.27 | 22.00 | 242.40 | 1,073.51 | 1.26 |
| `GET /products.php` | 752 | 0 | 0.00% | 77.78 | 22.00 | 107.65 | 658.78 | 1.25 |
| `GET /product_details.php?product_id=1` | 744 | 0 | 0.00% | 52.63 | 22.00 | 81.75 | 559.55 | 1.24 |
| `GET /search_product.php?...` | 739 | 0 | 0.00% | 85.46 | 22.00 | 171.00 | 1,028.40 | 1.24 |

The platform achieved an **APDEX score of `0.986`** (`T = 500 ms`, `F = 1,500 ms`), **zero errors (`0.00%`) across all 2,992 dynamic requests**, and a median response time of **`22 ms`** (**Figure 1**).

![Figure 1: Apache JMeter HTML Dashboard summary showing 2,992 requests, 0.00% error rate, APDEX 0.986, and per-endpoint latency percentiles (02-jmeter-html-dashboard-safe-mode.png).](screenshots/02-jmeter-html-dashboard-safe-mode.png)
*Figure 1: Apache JMeter HTML Dashboard summary showing 2,992 requests, 0.00% error rate, APDEX 0.986, and 4.99 TPS throughput (`02-jmeter-html-dashboard-safe-mode.png`).*

### 4.2.3 End-to-End Auto Scaling Verification (`1 → 2 → 3 → 2 → 1`)

During and immediately after the 10-minute JMeter run, `enpm818n-team3-storefront-asg` demonstrated a complete, symmetric scale-out and scale-in lifecycle across Availability Zones, verified via `AWS Console → EC2 → Auto Scaling Groups → enpm818n-team3-storefront-asg → Activity` (**Appendix Figure A2**) and `Monitoring` (**Appendix Figure A3**):

| Timestamp (EST) | Scaling Transition | Target Instance ID | Triggering CloudWatch Alarm & Policy | Outcome |
| :--- | :--- | :--- | :--- | :---: |
| `20:08:21` | Scale-out `1 → 2` | `i-00041d141bcd57c88` | `enpm818n-custom-team3-requests-high` → `enpm818n-team3-requests-scale-out` | `Successful` |
| `20:14:15` | Scale-out `2 → 3` | `i-063b8686aac25bb4e` | `enpm818n-custom-team3-requests-high` → `enpm818n-team3-requests-scale-out` | `Successful` |
| `20:26:11` | Scale-in `3 → 2` | `i-063b8686aac25bb4e` | `enpm818n-custom-team3-demand-low` → `enpm818n-team3-scale-in` | `Successful` |
| `20:32:16` | Scale-in `2 → 1` | `i-073cd65d851c217dd` | `enpm818n-custom-team3-demand-low` → `enpm818n-team3-scale-in` | `Successful` |

As captured on the Phase 4 CloudWatch Operational Dashboard (**Figure 2**), the ALB recorded **3,015 total requests** during the test plateau with **0% 5XX error rate**, while `Auto Scaling Capacity` traced a textbook `1 → 2 → 3 → 2 → 1` step profile and `enpm818n-custom-team3-demand-low` transitioned into `ALARM` after traffic subsided to reclaim idle capacity.

![Figure 2: CloudWatch Operational Dashboard showing system alarms, EC2 CPU utilization, symmetric 1-2-3-2-1 Auto Scaling capacity, 3,015 ALB request wave, and 0% 5XX error rate (06-cloudwatch-dashboard-overview.png).](screenshots/06-cloudwatch-dashboard-overview.png)
*Figure 2: CloudWatch Operational Dashboard (`enpm818n-team3-monitoring-dashboard`) displaying alarms, EC2 CPU, symmetric `1 → 2 → 3 → 2 → 1` Auto Scaling capacity, ALB request wave, and 0% 5XX error rate (`06-cloudwatch-dashboard-overview.png`).*

Additionally, a companion CPU stress script (`phase4/scripts/run_cpu_stress.sh`) targeting the AMI's pre-installed `stress-ng` binary (`85%` CPU load for `900s` to span two 300-second periods of `enpm818n-cpu-team3-high`) is integrated alongside the disabled-by-default bastion toggle (`terraform/phase4-testing-access.tf`) for optional CPU-specific scaling validation.

### 4.2.4 RDS MySQL Heavy Query Performance (Mandatory TLS)

Because `enpm818n-team3-mysql` (`db.t4g.micro`, Multi-AZ, MySQL 8.4) resides in isolated private subnets with `require_secure_transport = 1`, database stress testing was executed from `enpm818n-team3-ami-builder` (which attaches `enpm818n-team3-app-sg` for TCP 3306 access) via temporary EC2 Instance Connect access following `phase4/scripts/run_rds_stress.sh`. Credentials were retrieved securely from `AWS Console → Secrets Manager → enpm818n-team3-app-db`, and `mysqlslap` was invoked with `--ssl-mode=VERIFY_CA` (verifying `/etc/ssl/certs/enpm818n-rds-ca.pem`) and `--no-drop` using read-only multi-table `CROSS JOIN` + `SHA2(..., 512)` + `ORDER BY RAND()` queries so all seeded tables in `ecommerce_1` remained unmodified.

- **Sustained Heavy Query Load (`20:40–20:43 EST`)**: RDS `CPUUtilization` surged from a **`3.91%` baseline** (`20:39 EST`) to **`17.24%`** (`20:40 EST`) and peaked at **`91.19%`** (`20:41 EST`) under **`26` concurrent database connections** (**Figure 3**). `WriteLatency` remained minimal at `0.00045 s` (~0.45 ms), and `ReadLatency` stayed near `0 ms` due to InnoDB buffer pool caching.
- **Timed Benchmark (`25` concurrent clients × `20` queries/client = `500` heavy queries/iteration, `3` iterations)**: Completed in an **average of `1.277 s`** (min `1.263 s`, max `1.304 s`) with zero dropped connections (**Appendix Figure A4**, `05-rds-mysqlslap-tls-benchmark.png`).
- **Post-Test Hygiene**: Immediately upon completion, `enpm818n-team3-ami-builder` was stopped and the temporary EC2 Instance Connect security group rule was revoked.

![Figure 3: CloudWatch Dashboard bottom view capturing ALB target response time below the 500 ms line, RDS MySQL spike to 91.19% CPU and 26 connections, and WAFv2 allowed traffic with zero blocks (07-cloudwatch-dashboard-rds-and-waf.png).](screenshots/07-cloudwatch-dashboard-rds-and-waf.png)
*Figure 3: CloudWatch Dashboard showing ALB response time well below the 500 ms threshold, RDS MySQL surging to 91.19% CPU / 26 connections under TLS `mysqlslap`, and AWS WAFv2 allowing ~300 req/min with 0 blocked requests (`07-cloudwatch-dashboard-rds-and-waf.png`).*

---

## 4.3 System Monitoring and Security Event Auditing

### 4.3.1 CloudWatch Dashboard Configuration

The centralized dashboard `enpm818n-team3-monitoring-dashboard` (`phase4/terraform/cloudwatch_dashboard.tf`), verified at `AWS Console → CloudWatch → Dashboards → enpm818n-team3-monitoring-dashboard`, consolidates full-stack visibility at 60-second resolution across six rows:

1. **System Alarms Status**: Aggregates Phase 1 scaling alarms (`enpm818n-cpu-team3-high`, `enpm818n-custom-team3-requests-high`, `enpm818n-custom-team3-demand-low`) and exposes `extra_alarm_arns` in `phase4/terraform/variables.tf` so Phase 3 latency and error-rate alarms attach seamlessly once merged.
2. **Compute & Elasticity**: Side-by-side EC2 ASG `CPUUtilization` (annotated with the `60%` scale-out threshold) and `GroupDesiredCapacity` vs. `GroupInServiceInstances`.
3. **Traffic & Reliability**: Per-minute ALB `RequestCount` paired with 4XX/5XX counts and a CloudWatch **Metric Math** formula computing real-time **5XX Error Rate (%)** without gaps when error counts are zero.
4. **Latency & Database Health**: ALB `TargetResponseTime` (Avg & p95 against a `500 ms` threshold line) alongside RDS `CPUUtilization`, `DatabaseConnections`, `ReadLatency`, and `WriteLatency`.
5. **Perimeter Security (Phase 2 Integration)**: AWS WAFv2 `AllowedRequests`, `BlockedRequests (ALL)`, and `BlockedRequests (enpm818n-custom-rate-limit)` for `enpm818n-team3-waf`.

### 4.3.2 AWS CloudTrail Security Event Logging

To establish an immutable audit trail across all AWS regions and global IAM/STS services, `phase4/terraform/cloudtrail.tf` provisioned `enpm818n-team3-cloudtrail` configured with:

- **Multi-region management events** (`include_global_service_events = true`, `is_multi_region_trail = true`) — leveraging AWS's free first management-events trail copy while avoiding per-event Data Events charges.
- **Log integrity validation** (`enable_log_file_validation = true`) using SHA-256 digest files to detect post-delivery tampering.
- **Hardened S3 storage** (`enpm818n-team3-cloudtrail-logs-361769595099`) with all public access blocked, `AES256` server-side encryption at rest, 30-day automatic lifecycle expiration, and a bucket policy scoped with `aws:SourceArn` to mitigate confused-deputy risks.

Verification via `phase4/scripts/verify_monitoring.sh` and `AWS Console → CloudTrail → Trails → enpm818n-team3-cloudtrail` confirmed `IsLogging = True`, `LatestDeliveryError = None`, and active log delivery to S3 (**Appendix Figure A5**, `08-cloudtrail-status-and-bucket.png`). Inspecting `AWS Console → CloudTrail → Event history` (`Read-only = false`, **Figure 4**) captured concrete security and operational events:

- **`AuthorizeSecurityGroupIngress`**: Logged the live temporary HTTPS rule change by `chandler` (`19:54:38 EST`) as well as historical rule updates by `alex` and `bhavna-cloud-computing-user`.
- **`RunInstances` & `RegisterTargets`**: Captured both automated EC2 launches (`20:08:20` and `20:14:14 EST`) performed by `AutoScaling` during load testing.
- **`ConsoleLogin`**: Recorded interactive logins (`chandler`, `root`, `alex`) and flagged an anonymized failed login attempt (`HIDDEN_DUE_TO_SECURITY_REASONS`).
- **Governance actions**: `CreateTrail`, `StartLogging`, `PutDashboard`, `CreateBudget`, `EnableMetricsCollection`, and `ActivateEmailContact`.

![Figure 4: AWS CloudTrail Event history capturing live management and security events including AuthorizeSecurityGroupIngress, ConsoleLogin, CreateTrail, PutDashboard, and EnableMetricsCollection (09-cloudtrail-security-events.png).](screenshots/09-cloudtrail-security-events.png)
*Figure 4: AWS CloudTrail Event history (`Read-only = false`) auditing live security group modifications, console logins, and Phase 4 resource creation (`09-cloudtrail-security-events.png`).*

---

## 4.4 Cost Analysis and Optimization Recommendations

All billing metrics were collected via `phase4/scripts/export_cost_report.sh` (using `aws ce get-cost-and-usage` with a `RECORD_TYPE` filter excluding `Credit` and `Refund` so actual `UnblendedCost` per service is accurately represented) and verified in `AWS Console → Billing and Cost Management`.

### 4.4.1 Cost Breakdown

Across the active deployment window (`2026-11-28` to `2026-12-03`), total observed AWS spend was **\$13.51 USD**:
- **November (`2026-11-03` – `2026-12-01`)**: **\$5.82 USD** (primarily the one-time **\$3.00** `Amazon Registrar` domain registration for `enpm818n-team3.click` plus initial Phase 1–2 deployment on Nov 29–30).
- **December Month-to-Date (`2026-12-01` – `2026-12-04`)**: **\$8.12 USD** (matching AWS Budgets exactly):

| Rank | AWS Service | Dec MTD Cost (USD) | Share of Spend | Associated Team 3 Resource |
| :---: | :--- | :---: | :---: | :--- |
| **1** | **Amazon Relational Database Service** | **\$2.28** | **28.1%** | `enpm818n-team3-mysql` (`db.t4g.micro`, **Multi-AZ**, 20 GB gp3) |
| **2** | **Amazon Virtual Private Cloud** | **\$1.80** | **22.2%** | Secrets Manager Interface VPC Endpoint (2 AZs) + Public IPv4 |
| **3** | **Amazon Elastic Load Balancing** | **\$1.35** | **16.6%** | `enpm818n-team3-alb` (fixed hourly ALB + LCU usage) |
| **4** | **AWS WAF** | **\$1.00** | **12.4%** | `enpm818n-team3-waf` (1 Web ACL + 8 rules + CW Logs) |
| **5** | **Amazon EC2 - Compute** | **\$0.61** | **7.6%** | ASG `t3.micro` (1 baseline, burst to 3 during load testing) |
| **6** | **Amazon Route 53** | **\$0.50** | **6.2%** | Public Hosted Zone (`enpm818n-team3.click`) |
| 7 | Tax | \$0.30 | 3.7% | Applicable taxes |
| 8 | EC2 - Other | \$0.17 | 2.0% | Encrypted EBS `gp3` volumes |
| 9 | AWS Secrets Manager | \$0.10 | 1.2% | `enpm818n-team3-app-db` & RDS managed master secret |
| **—** | **Total (Dec 1 – Dec 4)** | **\$8.12** | **100.0%** | **Forecasted full-month run rate: \$45.07** |

### 4.4.2 Budget Setup

Using `phase4/terraform/budgets.tf`, Team 3 provisioned **`enpm818n-team3-monthly-budget`** with a **\$50.00/month** cost ceiling and dual email notifications (verified via `ActivateEmailContact`):
- **Actual Spend Alert**: Triggers when monthly actual spend exceeds **80% (\$40.00)**.
- **Forecasted Spend Alert**: Early warning when AWS projects month-end spend will exceed **100% (\$50.00)**.

Verified at `AWS Console → Billing and Cost Management → Budgets → Overview` (**Appendix Figure A6**, `10-aws-budgets-configuration.png`), the budget reports **`Status: OK / Healthy`** with **\$8.12 actual (`16.24%`)** and **\$45.07 forecasted**.

### 4.4.3 Charts and Reports

**Figure 5** presents the daily stacked bar chart exported from `AWS Console → Billing and Cost Management → Cost Explorer` (`Granularity = Daily`, `Group by = Service`). The chart highlights a **\$5.35 spike on Nov 30** caused by the one-time \$3.00 domain purchase coinciding with Phase 1–2 deployment, followed by a steady operational run rate of **\$2.96–\$3.73/day** on Dec 1–2 and **\$1.43 partial day** on Dec 3.

![Figure 5: AWS Cost Explorer daily stacked bar chart grouped by service with itemized breakdown totaling $13.51 across Nov 28 to Dec 3, 2026 (11-cost-explorer-daily-by-service.png).](screenshots/11-cost-explorer-daily-by-service.png)
*Figure 5: AWS Cost Explorer daily cost trend grouped by service and itemized service breakdown totaling \$13.51 (`11-cost-explorer-daily-by-service.png`).*

### 4.4.4 Usage Insights

- **Top two services drive >50% of ongoing spend**: Multi-AZ RDS (`28.1%`) doubles database compute and storage hourly rates to achieve automated failover, while the 2-AZ Secrets Manager VPC Interface Endpoint (`22.2%`) is the second-largest ongoing cost. Importantly, choosing a VPC Endpoint over a NAT Gateway already saved the team ~55% (~\$14.60/mo vs. ~\$32+/mo + data processing).
- **Fixed security & ingress overhead**: ALB (`16.6%`) and AWS WAF (`12.4%`) together account for 29% of ongoing spend regardless of traffic volume.
- **Zero-cost Phase 4 governance**: Deploying the first CloudTrail management-events trail, the first CloudWatch Dashboard (free tier covers up to 3 dashboards), and an alert-only AWS Budget added **\$0.00** in recurring service charges.

### 4.4.5 Optimization Recommendations (Reserved Instances, Savings Plans & Architecture)

Because automated Cost Explorer SP/RI recommendation APIs (`sp_recommendations.json`, `rds_ri_recommendations.json`) returned empty arrays due to the short (~4-day) deployment history, the following concrete production recommendations are quantified directly from Team 3's measured service profile:

1. **Compute Savings Plans for Baseline EC2 + Spot/On-Demand for Burst**: Purchase a **1-Year, No-Upfront Compute Savings Plan** sized strictly to the 24×7 baseline (`1 × t3.micro`) to save **~25–30%** while preserving flexibility to shift instance families or adopt containers. Leave peak burst capacity (instances #2–3 launched during traffic spikes) on **On-Demand** or an **ASG Mixed Instances Policy with Spot** (saving up to **70–90%** on burst hours) rather than over-committing Savings Plans to idle peak capacity.
2. **RDS Reserved Instances (or Database Savings Plans)**: Compute Savings Plans do **not** apply to RDS. Because RDS Multi-AZ is the #1 cost driver (`28.1%`), a **1-Year, No-Upfront RDS Reserved Instance** on `db.t4g.micro` Multi-AZ reduces steady-state database compute charges by **~27–34%**.
3. **EC2 Graviton Right-Sizing (`t3.micro` → `t4g.micro`)**: RDS already utilizes Arm64 Graviton (`db.t4g.micro`). Migrating the storefront AMI from x86 `t3.micro` to Graviton `t4g.micro` lowers compute costs by an additional **~20%** with equal or better price-performance.
4. **Operational Hygiene & Dev Scheduling**: Keep `enpm818n-team3-ami-builder` stopped outside maintenance windows (eliminating ~\$11.24/mo in idle compute + public IPv4 charges). In non-production/course development, setting `multi_az = false` and running `terraform destroy` outside active testing reduces spend by **60–80%**.
5. **Phase 3 CloudFront Caching Synergy**: Offloading static images, CSS, and JavaScript to CloudFront + S3 reduces ALB LCU usage, WAF inspection volume, and EC2 request load.

| Workload Component | On-Demand Baseline (Monthly Est.) | Recommended Commitment / Optimization | Optimized Monthly Est. | Est. Annual Savings |
| :--- | :---: | :--- | :---: | :---: |
| **EC2 Baseline (`1 × t3.micro`, 730 hrs)** | ~\$7.59 | 1-Year No-Upfront Compute SP + migrate to `t4g.micro` | ~\$4.40–\$5.40 | ~\$26–\$38/yr (**29–42%**) |
| **EC2 Burst (`2 × t3.micro` peaks)** | Variable | On-Demand or ASG Mixed Instances (Spot) | Up to 70–90% off burst | Eliminates idle commitment waste |
| **RDS MySQL (`db.t4g.micro` Multi-AZ)** | ~\$23.36 *(compute)* | 1-Year No-Upfront RDS Reserved Instance | ~\$15.50–\$17.00 | ~\$76–\$94/yr (**27–34%**) |
| **Builder EC2 (`ami-builder`)** | ~\$11.24 *(if 24×7)* | Keep `stopped` when unused | \$0.00 compute | ~\$135/yr (**100%**) |
| **Non-Production Dev Stack** | ~\$45.07 *(Budget forecast)* | Single-AZ + scheduled `terraform destroy` | ~\$9–\$18/mo | **60–80%** dev spend reduction |

---

## 4.5 Lessons Learned and Future Improvements

### Lessons Learned

1. **Auto Scaling Group metrics require explicit opt-in**: CloudWatch does not emit `GroupDesiredCapacity` or `GroupInServiceInstances` by default; enabling 1-minute metrics in `terraform/autoscaling.tf` ensured accurate elasticity graphs without state drift.
2. **Load-test pacing must respect WAF controls**: An unthrottled single-IP JMeter run trips Phase 2's `2,000 req/5 min` WAF rate limit within seconds; adding `ConstantThroughputTimer` (`300 req/min`) achieved `0.00%` error across `2,992` requests while triggering full `1 → 2 → 3 → 2 → 1` scaling.
3. **Private-subnet security requires controlled testing access**: With no NAT Gateway in the private subnets, running TLS-verified `mysqlslap` via `ami-builder` (using temporary, immediately revoked EC2 Instance Connect access) allowed authentic `91.19%` RDS stress validation without compromising subnet isolation.
4. **Isolated Terraform state improves team velocity**: Separating `phase4/terraform/` from the Phase 1–2 local state prevented state conflicts and allowed safe, independent resource management.
5. **Short billing history limits automated RI/SP APIs**: Combining Cost Explorer raw `UnblendedCost` exports (excluding Credits) with architectural pricing models ensures meaningful cost optimization analysis even on freshly deployed accounts.

### Future Improvements

- **Remote Terraform State Backend**: Migrate both `terraform/` and `phase4/terraform/` to an encrypted S3 backend with state locking for seamless multi-engineer CI/CD collaboration.
- **Real-Time Security Alerting**: Stream CloudTrail events to CloudWatch Logs with Metric Filters and SNS alerts for root logins, unauthorized API calls, IAM edits, and Security Group changes.
- **Phase 3 Observability Expansion**: Append Phase 3 `enpm818n-latency` and `enpm818n-errorrates` ARNs to `extra_alarm_arns` and add CloudFront cache-hit-ratio widgets to the Phase 4 Dashboard.
- **Cloud-Native Modernization & DR**: Evaluate Aurora Serverless v2 or Graviton-based ECS Fargate to cut idle baseline costs, paired with cross-region automated backup replication for multi-region disaster recovery.

---

## Appendix A: Supporting Phase 4 Verification Evidence

### A.1 Referenced Source & Script Files

- **Phase 4 Terraform IaC**: `phase4/terraform/main.tf`, `variables.tf`, `cloudwatch_dashboard.tf`, `cloudtrail.tf`, `budgets.tf`, `outputs.tf`, `terraform.tfvars.example`
- **Root Integration Hooks**: `terraform/autoscaling.tf`, `terraform/app-launch.tf`, `terraform/phase4-testing-access.tf`
- **Load-Testing & Audit/Cost Scripts**: `phase4/load-testing/enpm818n-load-test.jmx`, `phase4/scripts/run_jmeter.sh`, `run_cpu_stress.sh`, `run_rds_stress.sh`, `verify_monitoring.sh`, `export_cost_report.sh`

### A.2 Supporting Verification Figures

![Figure A1: Phase 4 Terraform outputs showing provisioned Dashboard URL, CloudTrail ARN, encrypted S3 bucket, Budget name, and auto-discovered Phase 1-2 targets (01-phase4-terraform-apply-outputs.png).](screenshots/01-phase4-terraform-apply-outputs.png)
*Figure A1: `phase4/terraform` deployment outputs confirming all 8 provisioned resources and discovered targets (`01-phase4-terraform-apply-outputs.png`).*

![Figure A2: Auto Scaling Group Activity history confirming all four Successful scaling events from 1 to 2 to 3 and back to 1 (03-asg-activity-scale-out-and-in.png).](screenshots/03-asg-activity-scale-out-and-in.png)
*Figure A2: EC2 Auto Scaling Group Activity history recording all four `Successful` scale-out and scale-in events (`03-asg-activity-scale-out-and-in.png`).*

![Figure A3: Auto Scaling Group Monitoring graphs showing symmetric 1-2-3-2-1 curves for Desired Capacity and In Service Instances (04-asg-monitoring-capacity-graph.png).](screenshots/04-asg-monitoring-capacity-graph.png)
*Figure A3: ASG Monitoring tab confirming 1-minute capacity metrics (`GroupDesiredCapacity`, `GroupInServiceInstances`) across the full scaling cycle (`04-asg-monitoring-capacity-graph.png`).*

![Figure A4: mysqlslap TLS benchmark output showing 25 concurrent clients running 20 heavy read-only queries each in an average of 1.277 seconds (05-rds-mysqlslap-tls-benchmark.png).](screenshots/05-rds-mysqlslap-tls-benchmark.png)
*Figure A4: `mysqlslap` TLS benchmark output against `enpm818n-team3-mysql` (`1.277 s` average across 25 concurrent clients, `05-rds-mysqlslap-tls-benchmark.png`).*

![Figure A5: CloudTrail configuration page confirming multi-region logging enabled, log file validation enabled, and active delivery to encrypted S3 bucket (08-cloudtrail-status-and-bucket.png).](screenshots/08-cloudtrail-status-and-bucket.png)
*Figure A5: `enpm818n-team3-cloudtrail` status confirming multi-region logging, SHA-256 log validation, and active S3 delivery (`08-cloudtrail-status-and-bucket.png`).*

![Figure A6: AWS Budgets overview showing enpm818n-team3-monthly-budget configured at $50.00 with $8.12 actual spend and $45.07 monthly forecast (10-aws-budgets-configuration.png).](screenshots/10-aws-budgets-configuration.png)
*Figure A6: AWS Budgets overview displaying `enpm818n-team3-monthly-budget` (`$50.00` monthly cap, `$8.12` actual spend, `$45.07` forecasted, `10-aws-budgets-configuration.png`).*
