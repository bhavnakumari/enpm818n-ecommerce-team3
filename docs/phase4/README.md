# Phase 4 — Testing, Monitoring, and Cost Optimization Documentation

This document records the Phase 4 integration scope, modifications made to
existing repository files, executed scripts/IaC references (by filename rather
than embedded code), AWS Console verification paths, live test results, and
cost optimization analysis for **ENPM818N Team 3** (AWS Account `361769595099`,
Region `us-east-1`, executed on **December 3, 2026**).

> **Final Report Draft (with inline figures & Appendix)**: See [report.md](report.md) for the narrative, submission-ready Phase 4 report section with embedded screenshots (`Figure 1`–`Figure 5` inline and `Figure A1`–`Figure A6` in Appendix A).

---

## 1. Repository Change Scope and Feature Mapping

To avoid conflicts with the team's existing local Terraform state in
`terraform/`, Phase 4 is deployed as an **independent Terraform root module**
under `phase4/terraform/` using read-only AWS data sources, paired with minimal,
disabled-by-default hooks in the root repository.

### 1.1 Modifications to Existing Root Repository Files

| File                                                                           | Change Type           | Exact Modification                                                                                                                                                                              | Functional Purpose & Live Impact                                                                                                                                                              |
| :----------------------------------------------------------------------------- | :-------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [terraform/autoscaling.tf](../../terraform/autoscaling.tf)                     | Modified              | Added 1-minute `metrics_granularity` and `enabled_metrics` (`GroupDesiredCapacity`, `GroupInServiceInstances`, `GroupMinSize`, `GroupMaxSize`) to `aws_autoscaling_group.app`.                  | Non-disruptive. Ensures Auto Scaling continuously publishes instance capacity metrics to CloudWatch without drifting against CLI settings.                                                    |
| [terraform/phase4-testing-access.tf](../../terraform/phase4-testing-access.tf) | Added (isolated hook) | Defined disabled-by-default toggles `enable_phase4_bastion_ssh` (`false`) and `phase4_tester_cidrs` (`[]`) for temporary `builder-sg -> app-sg` SSH (TCP 22) and tester HTTPS (TCP 443) access. | **Zero live impact by default**; leaves `terraform/security.tf` untouched and preserves flexibility to toggle access off immediately or adopt SSM Session Manager without altering `phase4/`. |
| [terraform/app-launch.tf](../../terraform/app-launch.tf)                       | Modified              | Added conditional `key_name` referencing `aws_key_pair.builder` only when `enable_phase4_bastion_ssh` is `true` (otherwise `null`).                                                             | **Zero live impact by default.** Allows private storefront instances to accept temporary bastion SSH for `stress-ng` only when explicitly enabled.                                            |
| [.gitignore](../../.gitignore)                                                 | Modified              | Added ignore rules for `phase4/outputs/` and `*.jtl`.                                                                                                                                           | Keeps generated JMeter HTML dashboards, raw `.jtl` logs, and Cost Explorer JSON exports out of Git.                                                                                           |
| [README.md](../../README.md)                                                   | Modified              | Appended the Phase 4 summary and existing-file impact table.                                                                                                                                    | Keeps top-level project documentation synchronized across all phases.                                                                                                                         |

### 1.2 New Phase 4 Files and Code References

| File                                                                                                                                                                | Role / Executed Purpose                                                                                                                                                                                                                                    | Assignment Requirement                                        |
| :------------------------------------------------------------------------------------------------------------------------------------------------------------------ | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------ |
| [phase4/terraform/main.tf](../../phase4/terraform/main.tf)                                                                                                          | Configures AWS Provider `~> 6.0` locked to account `361769595099` and discovers existing ALB, ASG, and RDS via read-only data sources.                                                                                                                     | Isolated, reproducible IaC                                    |
| [phase4/terraform/variables.tf](../../phase4/terraform/variables.tf) & [terraform.tfvars.example](../../phase4/terraform/terraform.tfvars.example)                  | Supplies Team 3 naming defaults (`enpm818n-team3-*`), auto-includes the three Phase 1 scaling alarms, and reserves `extra_alarm_arns` for Phase 3 alarms (`latency`, `errorrates`).                                                                        | Naming compliance (`enpm818n-`) & cross-phase extensibility   |
| [phase4/terraform/cloudwatch_dashboard.tf](../../phase4/terraform/cloudwatch_dashboard.tf)                                                                          | Provisions `enpm818n-team3-monitoring-dashboard` (System Alarms, EC2 CPU, ASG Capacity, ALB RequestCount, ALB 4XX/5XX & Metric Math 5XX Error Rate, ALB TargetResponseTime, RDS MySQL Performance, and WAFv2 Protection).                                  | CloudWatch Dashboards (CPU, error rates, request counts, RDS) |
| [phase4/terraform/cloudtrail.tf](../../phase4/terraform/cloudtrail.tf)                                                                                              | Provisions multi-region `enpm818n-team3-cloudtrail` (management events, log file validation) writing to private AES256-encrypted S3 bucket `enpm818n-team3-cloudtrail-logs-361769595099` (30-day lifecycle, `aws:SourceArn` policy).                       | AWS CloudTrail security event logging                         |
| [phase4/terraform/budgets.tf](../../phase4/terraform/budgets.tf)                                                                                                    | Provisions `enpm818n-team3-monthly-budget` (\$50.00/month cap with `> 80%` actual and `> 100%` forecasted email notifications).                                                                                                                            | AWS Budgets cost control                                      |
| [phase4/terraform/outputs.tf](../../phase4/terraform/outputs.tf)                                                                                                    | Exports Dashboard Console URL, CloudTrail ARN/bucket, Budget name, and discovered ALB/ASG/RDS endpoints.                                                                                                                                                   | Operational verification                                      |
| [phase4/load-testing/enpm818n-load-test.jmx](../../phase4/load-testing/enpm818n-load-test.jmx) & [phase4/scripts/run_jmeter.sh](../../phase4/scripts/run_jmeter.sh) | Non-GUI Apache JMeter load test across four live PHP storefront pages (`/index.php`, `/products.php`, `/product_details.php?product_id=1`, `/search_product.php?search_data=Laptop&search_data_btn=Search`) with WAF-safe (`300 req/min`) and burst modes. | Apache JMeter load testing & Auto Scaling validation          |
| [phase4/scripts/run_cpu_stress.sh](../../phase4/scripts/run_cpu_stress.sh)                                                                                          | Executes AMI pre-installed `stress-ng` at 85% CPU load for `900s` (covering two full 300-second evaluation periods of `enpm818n-cpu-team3-high`).                                                                                                          | AMI `stress-ng` CPU stress test                               |
| [phase4/scripts/run_rds_stress.sh](../../phase4/scripts/run_rds_stress.sh)                                                                                          | Runs `mysqlslap` over mandatory TLS (`VERIFY_CA` with `/etc/ssl/certs/enpm818n-rds-ca.pem`) from `enpm818n-team3-ami-builder` using read-only cross-join/SHA2 queries with `--no-drop`.                                                                    | RDS MySQL performance under heavy queries                     |
| [phase4/scripts/verify_monitoring.sh](../../phase4/scripts/verify_monitoring.sh)                                                                                    | Enables/verifies ASG 1-minute capacity metrics, lists `enpm818n-*` CloudWatch alarm states, verifies CloudTrail `IsLogging`, and queries security audit events.                                                                                            | Monitoring & CloudTrail audit verification                    |
| [phase4/scripts/export_cost_report.sh](../../phase4/scripts/export_cost_report.sh)                                                                                  | Queries AWS Cost Explorer (excluding Credits/Refunds) for daily/monthly service breakdowns plus Compute Savings Plans and RDS Reserved Instance recommendations.                                                                                           | Cost Explorer & SP/RI analysis                                |

---

## 2. AWS Console Navigation & Verification Map

All Phase 4 resources, live scaling behavior, security logs, and billing reports
were verified in the AWS Management Console (`us-east-1` / `Global`) using the
following hierarchical paths:

- **Infrastructure & Auto Scaling Verification**
  - `AWS Console` → `EC2` → `Load Balancers` → `enpm818n-team3-alb` → `Security` → `enpm818n-team3-alb-sg` _(temporarily permitted tester HTTPS 443 during JMeter execution)_
  - `AWS Console` → `EC2` → `Auto Scaling Groups` → `enpm818n-team3-storefront-asg`
    - `Activity` _(verified full `1 → 2 → 3 → 2 → 1` scale-out and scale-in history)_
    - `Monitoring` → `Auto Scaling` _(verified 1-minute `GroupDesiredCapacity` and `GroupInServiceInstances` graphs)_
  - `AWS Console` → `EC2` → `Instances` → `enpm818n-team3-ami-builder` → `Connect` → `EC2 Instance Connect` _(temporarily started to execute RDS TLS benchmark, then stopped and access revoked)_
  - `AWS Console` → `Secrets Manager` → `Secrets` → `enpm818n-team3-app-db` → `Secret value` → `Retrieve secret value` _(retrieved application DB credentials without storing passwords in Git)_
- **Centralized Monitoring**
  - `AWS Console` → `CloudWatch` → `Dashboards` → `enpm818n-team3-monitoring-dashboard` _(time range `1h`, verified alarms, EC2 CPU, ASG capacity, ALB request wave, 0% 5XX error rate, latency, RDS CPU/connections spike, and WAF allow/block metrics)_
- **Security Event Auditing**
  - `AWS Console` → `CloudTrail` → `Trails` → `enpm818n-team3-cloudtrail` _(verified `Logging: ON`, `Multi-region trail: Yes`, `Log file validation: Enabled`, and S3 log delivery to `enpm818n-team3-cloudtrail-logs-361769595099`)_
  - `AWS Console` → `CloudTrail` → `Event history` _(filtered `Read-only = false` to verify `AuthorizeSecurityGroupIngress`, `RunInstances`, `RegisterTargets`, `CreateTrail`, `PutDashboard`, `CreateBudget`, `ConsoleLogin`, and `ActivateEmailContact`)_
- **Budgeting & Cost Analysis**
  - `AWS Console` → `Billing and Cost Management` → `Budgets` → `Overview` → `enpm818n-team3-monthly-budget` _(verified \$50.00 monthly limit, \$8.12 actual spend, \$45.07 forecast, and email recipient verification)_
  - `AWS Console` → `Billing and Cost Management` → `Cost Explorer` _(set `Granularity = Daily`, `Group by = Service`, stacked bar chart to inspect daily spending trends and service breakdown)_

---

## 3. Executed Tests and Verified Results

### 3.1 Phase 4 Infrastructure Deployment

- **Executed files**: [phase4/terraform/main.tf](../../phase4/terraform/main.tf), [variables.tf](../../phase4/terraform/variables.tf), [cloudwatch_dashboard.tf](../../phase4/terraform/cloudwatch_dashboard.tf), [cloudtrail.tf](../../phase4/terraform/cloudtrail.tf), [budgets.tf](../../phase4/terraform/budgets.tf), [outputs.tf](../../phase4/terraform/outputs.tf)
- **Result**: `Apply complete! Resources: 8 added, 0 changed, 0 destroyed.`
  - CloudWatch Dashboard: `enpm818n-team3-monitoring-dashboard`
  - CloudTrail: `enpm818n-team3-cloudtrail` → S3 Bucket `enpm818n-team3-cloudtrail-logs-361769595099`
  - AWS Budget: `enpm818n-team3-monthly-budget` (\$50.00/month, recipient `chuang09@umd.edu` verified)
  - Auto-discovered Phase 1–2 targets: ALB `enpm818n-team3-alb-2147059164.us-east-1.elb.amazonaws.com`, ASG `enpm818n-team3-storefront-asg`, RDS `enpm818n-team3-mysql.cq98ymcy8xut.us-east-1.rds.amazonaws.com`

### 3.2 Storefront Traffic Stress Test (Apache JMeter — WAF-Safe Mode)

- **Executed files**: [phase4/load-testing/enpm818n-load-test.jmx](../../phase4/load-testing/enpm818n-load-test.jmx) via [phase4/scripts/run_jmeter.sh](../../phase4/scripts/run_jmeter.sh) parameters (`20` threads, `60s` ramp-up, `600s` duration, `300 req/min` pacing)
- **Test window**: `2026-12-03 20:03–20:13 EST`

| Endpoint                                                            |  Samples  | Failures |  Error %  | Avg Latency  |    Median    |   95th pct    |   99th pct    |  Throughput  |
| :------------------------------------------------------------------ | :-------: | :------: | :-------: | :----------: | :----------: | :-----------: | :-----------: | :----------: |
| **Total (All Pages)**                                               | **2,992** |  **0**   | **0.00%** | **96.07 ms** | **22.00 ms** | **214.00 ms** | **905.55 ms** | **4.99 TPS** |
| `GET /index.php`                                                    |    757    |    0     |   0.00%   |  167.27 ms   |   22.00 ms   |   242.40 ms   |  1,073.51 ms  |   1.26 TPS   |
| `GET /products.php`                                                 |    752    |    0     |   0.00%   |   77.78 ms   |   22.00 ms   |   107.65 ms   |   658.78 ms   |   1.25 TPS   |
| `GET /product_details.php?product_id=1`                             |    744    |    0     |   0.00%   |   52.63 ms   |   22.00 ms   |   81.75 ms    |   559.55 ms   |   1.24 TPS   |
| `GET /search_product.php?search_data=Laptop&search_data_btn=Search` |    739    |    0     |   0.00%   |   85.46 ms   |   22.00 ms   |   171.00 ms   |  1,028.40 ms  |   1.24 TPS   |

- **APDEX**: `0.986` (`T = 500 ms`, `F = 1,500 ms`); ALB recorded `3,015` total requests with **0% 5XX error rate** and **0 WAF blocks** (~300 `AllowedRequests/min`, staying below `enpm818n-custom-rate-limit` of 2,000 req/5 min).

#### Verified Auto Scaling Lifecycle (`1 → 2 → 3 → 2 → 1`)

| Timestamp (EST) | Scaling Action    | Instance ID           | Triggering Alarm & Policy                                                   |    Status    |
| :-------------- | :---------------- | :-------------------- | :-------------------------------------------------------------------------- | :----------: |
| `20:08:21`      | Scale-out `1 → 2` | `i-00041d141bcd57c88` | `enpm818n-custom-team3-requests-high` → `enpm818n-team3-requests-scale-out` | `Successful` |
| `20:14:15`      | Scale-out `2 → 3` | `i-063b8686aac25bb4e` | `enpm818n-custom-team3-requests-high` → `enpm818n-team3-requests-scale-out` | `Successful` |
| `20:26:11`      | Scale-in `3 → 2`  | `i-063b8686aac25bb4e` | `enpm818n-custom-team3-demand-low` → `enpm818n-team3-scale-in`              | `Successful` |
| `20:32:16`      | Scale-in `2 → 1`  | `i-073cd65d851c217dd` | `enpm818n-custom-team3-demand-low` → `enpm818n-team3-scale-in`              | `Successful` |

### 3.3 RDS MySQL Heavy Query Benchmark (Mandatory TLS)

- **Executed file**: [phase4/scripts/run_rds_stress.sh](../../phase4/scripts/run_rds_stress.sh) logic executed on `enpm818n-team3-ami-builder` (`10.30.1.243`) against private Multi-AZ RDS `enpm818n-team3-mysql` (`db.t4g.micro`, MySQL 8.4, database `ecommerce_1`) with `--ssl-mode=VERIFY_CA` and `--no-drop`.
- **Sustained heavy query load (`20:40–20:43 EST`)**:
  - `CPUUtilization`: rose from **`3.91%` baseline** (`20:39 EST`) to **`17.24%`** (`20:40 EST`) and peaked at **`91.19%`** (`20:41 EST`).
  - `DatabaseConnections`: jumped from **`0`** to **`26`** concurrent connections.
  - `WriteLatency`: `0.00045 s` (~0.45 ms) at peak; `ReadLatency`: ~0 ms (InnoDB buffer pool cache hits).
- **Timed benchmark run (`25` concurrent clients × `20` queries/client = `500` read-only SHA2 cross-join queries per iteration, `3` iterations)**:
  - Average execution time: **`1.277 s`** | Minimum: **`1.263 s`** | Maximum: **`1.304 s`**
  - Zero table/data loss verified (`--no-drop`, read-only `SELECT`).
- **Post-test cleanup**: Stopped `enpm818n-team3-ami-builder` and revoked the temporary EC2 Instance Connect ingress rule from `enpm818n-team3-builder-sg`.

### 3.4 EC2 CPU Stress (`stress-ng` Readiness)

- **Prepared files**: [phase4/scripts/run_cpu_stress.sh](../../phase4/scripts/run_cpu_stress.sh), [terraform/phase4-testing-access.tf](../../terraform/phase4-testing-access.tf), [terraform/app-launch.tf](../../terraform/app-launch.tf)
- **Status**: Script (`85%` load for `900s` to span two 300-second periods of `enpm818n-cpu-team3-high`) and disabled-by-default bastion toggle are integrated and validated. Full `1 → 2 → 3 → 2 → 1` Auto Scaling behavior was already proven live via JMeter traffic; CPU-specific `stress-ng` can be triggered anytime once the root Terraform state holder temporarily sets `enable_phase4_bastion_ssh = true`.

### 3.5 Monitoring & CloudTrail Security Audit Verification

- **Executed file**: [phase4/scripts/verify_monitoring.sh](../../phase4/scripts/verify_monitoring.sh) (backed by [phase4/terraform/cloudtrail.tf](../../phase4/terraform/cloudtrail.tf))
- **Verified status**: `IsLogging = True`, `LatestDeliveryError = None`, `LatestDeliveryTime = 2026-12-03T20:21:33-05:00`
- **Verified live security & operational events**:
  - `AuthorizeSecurityGroupIngress`: captured live SG modification by `chandler` (`19:54:38 EST`) alongside prior team changes by `alex` and `bhavna-cloud-computing-user`.
  - `RunInstances` & `RegisterTargets`: captured both JMeter-triggered Auto Scaling instance launches (`20:08:20 EST` and `20:14:14 EST`, `User: AutoScaling`).
  - `ConsoleLogin`: recorded interactive console sign-ins (`chandler`, `root`, `alex`) plus a failed-login audit entry (`HIDDEN_DUE_TO_SECURITY_REASONS`).
  - `CreateTrail`, `StartLogging`, `PutDashboard`, `CreateBudget`, `EnableMetricsCollection`, `ActivateEmailContact`: verified full audit trail of Phase 4 deployment itself.

---

## 4. Cost Analysis and Optimization Recommendations

- **Executed files**: [phase4/scripts/export_cost_report.sh](../../phase4/scripts/export_cost_report.sh) and [phase4/terraform/budgets.tf](../../phase4/terraform/budgets.tf)

### 4.1 Verified Cost Breakdown (Excluding Credits/Refunds)

Total observed spend across the active deployment window (`2026-11-28` to `2026-12-03`) in Cost Explorer is **\$13.51 USD** (November `2026-11-03`–`12-01` total **\$5.82**, including the one-time **\$3.00** `enpm818n-team3.click` domain registration; December month-to-date `2026-12-01`–`12-04` total **\$8.12**, matching AWS Budgets exactly).

#### December Month-to-Date Service Breakdown (`2026-12-01` to `2026-12-04`, Total: \$8.12 USD)

| Rank  | AWS Service                            | Actual Cost (USD) |   Share   | Deployed Team 3 Resource                                         |
| :---: | :------------------------------------- | :---------------: | :-------: | :--------------------------------------------------------------- |
| **1** | **Amazon Relational Database Service** |    **\$2.28**     | **28.1%** | `enpm818n-team3-mysql` (`db.t4g.micro`, **Multi-AZ**, 20 GB gp3) |
| **2** | **Amazon Virtual Private Cloud**       |    **\$1.80**     | **22.2%** | Secrets Manager VPC Endpoint (2 AZs) + Public IPv4 charges       |
| **3** | **Amazon Elastic Load Balancing**      |    **\$1.35**     | **16.6%** | `enpm818n-team3-alb` (fixed hourly ALB + LCU)                    |
| **4** | **AWS WAF**                            |    **\$1.00**     | **12.4%** | `enpm818n-team3-waf` (1 Web ACL + 8 rules + CW Logs)             |
| **5** | **Amazon EC2 - Compute**               |    **\$0.61**     | **7.6%**  | ASG `t3.micro` (1 baseline, scaled up to 3 during tests)         |
| **6** | **Amazon Route 53**                    |    **\$0.50**     | **6.2%**  | Public Hosted Zone (`enpm818n-team3.click`)                      |
|   7   | Tax                                    |      \$0.30       |   3.7%    | Applicable taxes                                                 |
|   8   | EC2 - Other                            |      \$0.17       |   2.0%    | Encrypted EBS `gp3` root volumes                                 |
|   9   | AWS Secrets Manager                    |      \$0.10       |   1.2%    | `enpm818n-team3-app-db` & RDS managed master secret              |

### 4.2 Usage Insights

- **Top two drivers represent >50% of ongoing spend**: Multi-AZ RDS (`28.1%`) doubles hourly database compute and storage cost for high availability, while the two-AZ Secrets Manager VPC Interface Endpoint (`22.2%`) is the second-largest ongoing cost—though still ~55% cheaper than running a NAT Gateway (~\$32+/month + data processing).
- **Nov 30 cost spike (\$5.35/day)**: Driven by the one-time \$3.00 Amazon Registrar domain purchase combined with the first full day of Phase 1–2 deployment, stabilizing to ~\$2.96–\$3.73/day afterward (projected ~\$45.07/month in AWS Budgets if left running 24×7).
- **Zero-cost Phase 4 monitoring/governance**: The first multi-region management-events CloudTrail copy and alert-only AWS Budget incur \$0 service fees (only minimal S3 storage with 30-day automatic expiration).

### 4.3 Budget Setup

- **Resource**: `enpm818n-team3-monthly-budget` (managed by [phase4/terraform/budgets.tf](../../phase4/terraform/budgets.tf))
- **Configuration**: \$50.00/month cap, `ACTUAL > 80%` and `FORECASTED > 100%` email notifications verified and active (`Status: OK / Healthy`, `16.24%` of monthly budget used, `\$45.07` forecasted).

### 4.4 Optimization Recommendations (RI, Savings Plans & Architecture)

Because automated Cost Explorer SP/RI recommendation APIs returned empty sets (`{}` / `[]`) due to the short (~4-day) workload history, the following quantified recommendations are derived directly from Team 3's measured service breakdown:

1. **Compute Layer — 1-Year No-Upfront Compute Savings Plans (Baseline Only) + Spot/On-Demand (Burst)**:
   - Commit a **Compute Savings Plan** only for the 24×7 baseline (`1 × t3.micro`) to save **~25–30%** while preserving flexibility to switch instance families (such as Graviton `t4g.micro`) or containers.
   - Keep peak burst instances (#2 and #3 observed during JMeter scaling) on **On-Demand** or an **ASG Mixed Instances Policy with Spot** (up to **70–90%** burst savings) rather than over-committing Savings Plans to idle peak capacity.
2. **Database Layer — 1-Year No-Upfront RDS Reserved Instance or Database Savings Plan**:
   - Compute Savings Plans do **not** cover Amazon RDS. Since RDS is the #1 cost driver (`28.1%`), a **1-Year No-Upfront RDS Reserved Instance** (or Database Savings Plan) on `db.t4g.micro` Multi-AZ saves **~25–35%** in steady-state production.
3. **Compute Graviton Migration (`t3.micro` → `t4g.micro`)**:
   - RDS already benefits from Arm64 Graviton (`db.t4g.micro`); migrating the storefront EC2 AMI to `t4g.micro` yields **~20%** lower compute cost with improved price-performance.
4. **Keep Temporary Build Instances Stopped & Teardown Idle Dev Environments**:
   - Keeping `enpm818n-team3-ami-builder` stopped outside maintenance windows eliminates unnecessary baseline EC2 and public IPv4 charges.
   - For non-production/course development, toggling `multi_az = false` and running `terraform destroy` outside demo/testing hours reduces overall monthly spend by **60–80%**.
5. **Phase 3 CloudFront Synergy**:
   - Serving static storefront assets from CloudFront + S3 reduces ALB LCU usage, WAF inspection counts, and EC2 request load.

#### Quantified 1-Year Production Commitment Comparison (`us-east-1` Estimates)

| Workload Component                                   |    On-Demand Baseline (Monthly Est.)    | Recommended Commitment / Optimization                          | Optimized Monthly Est. |      Est. Annual Savings       |
| :--------------------------------------------------- | :-------------------------------------: | :------------------------------------------------------------- | :--------------------: | :----------------------------: |
| **EC2 Baseline (`1 × t3.micro`, 730 hrs/mo)**        |                 ~\$7.59                 | 1-Year No-Upfront Compute SP + migrate to `t4g.micro`          |     ~\$4.40–\$5.40     |  ~\$26–\$38/yr (**~29–42%**)   |
| **EC2 Burst (`2 × t3.micro` peak capacity)**         |                Variable                 | Keep On-Demand or ASG Mixed Instances (Spot)                   | Up to 70–90% off burst |      Avoids idle SP waste      |
| **RDS MySQL (`db.t4g.micro`, Multi-AZ, 730 hrs/mo)** |          ~\$23.36 _(compute)_           | 1-Year No-Upfront RDS Reserved Instance                        |    ~\$15.50–\$17.00    |  ~\$76–\$94/yr (**~27–34%**)   |
| **Temporary Builder EC2 (`ami-builder`)**            | ~\$7.59 + ~\$3.65 IPv4 _(if left 24×7)_ | Keep `stopped` when unused                                     |     \$0.00 compute     |      ~\$135/yr (**100%**)      |
| **Non-Production / Course Dev Stack**                |      ~\$45.07 _(Budget forecast)_       | Single-AZ (`multi_az = false`) + scheduled `terraform destroy` |      ~\$9–\$18/mo      | **60–80%** dev spend reduction |

_(Storage, ALB fixed hourly charges, Route 53 Hosted Zone, and WAF base fees are not covered by Compute SP or RDS RI and are optimized separately via CloudFront caching and lifecycle cleanup.)_

---

## 5. Lessons Learned and Future Improvements

### 5.1 Lessons Learned (Observed During Live Execution)

1. **Auto Scaling Group capacity metrics are disabled by default**: Until 1-minute `enabled_metrics` (`GroupDesiredCapacity`, `GroupInServiceInstances`) were enabled on `enpm818n-team3-storefront-asg`, CloudWatch did not record instance count curves. Declaring them in [terraform/autoscaling.tf](../../terraform/autoscaling.tf) prevents future state drift.
2. **Load testing must align with WAF rate-limiting rules**: Phase 2's `enpm818n-custom-rate-limit` (2,000 requests per IP per 5 minutes) would block an unthrottled single-machine JMeter flood with HTTP 403 within seconds. Adding a `ConstantThroughputTimer` (`300 req/min`) in [phase4/load-testing/enpm818n-load-test.jmx](../../phase4/load-testing/enpm818n-load-test.jmx) achieved `0.00%` errors across `2,992` requests while reliably triggering full `1 → 2 → 3 → 2 → 1` scaling.
3. **Private-subnet isolation requires deliberate testing access**: Because Team 3 intentionally omitted a NAT Gateway (saving ~\$32/month), private storefront EC2 instances and RDS are unreachable from the public internet. Running TLS-verified `mysqlslap` from `enpm818n-team3-ami-builder` (with temporary EC2 Instance Connect access revoked immediately afterward) validated RDS at `91.19%` CPU without weakening private subnet isolation.
4. **Local Terraform state coordination**: Isolating Phase 4 into its own root module ([phase4/terraform/main.tf](../../phase4/terraform/main.tf)) with read-only data sources eliminated any risk of corrupting the Phase 1–2 local state while enabling independent `apply` and `destroy`.
5. **Short billing history affects automated RI/SP APIs**: Newly deployed student accounts lack the 30-day steady usage history required by Cost Explorer's automated recommendation endpoints; combining actual `UnblendedCost` exports (excluding Credits) with architectural pricing analysis produces actionable optimization guidance regardless.
6. **AWS Budgets email verification**: New email recipients added to AWS Budgets require explicit confirmation (`ActivateEmailContact`) before alert delivery activates.

### 5.2 Future Improvements

- **Remote Terraform State Backend**: Migrate root `terraform/` and `phase4/terraform/` from local state files to an encrypted S3 backend with native state locking so all teammates can safely collaborate via CI/CD.
- **Real-Time Security Alerting**: Stream `enpm818n-team3-cloudtrail` logs into CloudWatch Logs with Metric Filters + SNS notifications for high-risk events (root logins, unauthorized API calls, IAM policy changes, and Security Group modifications).
- **Phase 3 Dashboard & Alarm Integration**: Once Phase 3 merges, append `enpm818n-latency` and `enpm818n-errorrates` ARNs to `extra_alarm_arns` in `phase4/terraform/terraform.tfvars` and add CloudFront cache-hit-ratio widgets to `enpm818n-team3-monitoring-dashboard`.
- **Database & Compute Modernization**: Evaluate Amazon Aurora Serverless v2 or containerized compute (ECS Fargate) with Graviton (`t4g`) to reduce idle baseline cost while scaling smoothly under unpredictable e-commerce spikes, plus multi-region backup replication for disaster recovery.

---

## 6. Evidence Screenshots Index (`docs/phase4/screenshots/`)

Drop the 11 captured screenshots into `docs/phase4/screenshots/` using the exact
numbered filenames below (matching the `docs/phase2/screenshots/` convention):

|  #  | Filename                                                                                       | Captured Content                                                                                                                  |
| :-: | :--------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------------- |
| 01  | [01-phase4-terraform-apply-outputs.png](screenshots/01-phase4-terraform-apply-outputs.png)     | `phase4/terraform` outputs (Dashboard URL, CloudTrail ARN/S3, Budget, discovered endpoints)                                       |
| 02  | [02-jmeter-html-dashboard-safe-mode.png](screenshots/02-jmeter-html-dashboard-safe-mode.png)   | JMeter HTML report (`2,992` requests, `0.00%` error, APDEX `0.986`, `4.99 TPS`, median `22 ms`)                                   |
| 03  | [03-asg-activity-scale-out-and-in.png](screenshots/03-asg-activity-scale-out-and-in.png)       | ASG Activity showing all 4 `Successful` scaling events (`1 → 2 → 3 → 2 → 1`)                                                      |
| 04  | [04-asg-monitoring-capacity-graph.png](screenshots/04-asg-monitoring-capacity-graph.png)       | ASG Monitoring tab (`Desired Capacity` and `In Service Instances` symmetric `1 → 2 → 3 → 2 → 1` graph)                            |
| 05  | [05-rds-mysqlslap-tls-benchmark.png](screenshots/05-rds-mysqlslap-tls-benchmark.png)           | `mysqlslap` TLS benchmark output (`25` clients, `20` queries/client, avg `1.277 s`)                                               |
| 06  | [06-cloudwatch-dashboard-overview.png](screenshots/06-cloudwatch-dashboard-overview.png)       | `enpm818n-team3-monitoring-dashboard` overview (Alarms, CPU, `1→2→3→2→1` capacity, `3,015` ALB reqs, `0%` 5XX)                    |
| 07  | [07-cloudwatch-dashboard-rds-and-waf.png](screenshots/07-cloudwatch-dashboard-rds-and-waf.png) | Dashboard RDS spike (`91.19%` CPU, `26` connections) + WAFv2 Allowed/Blocked graph (`0` blocks)                                   |
| 08  | [08-cloudtrail-status-and-bucket.png](screenshots/08-cloudtrail-status-and-bucket.png)         | `enpm818n-team3-cloudtrail` (`Logging: ON`, `Multi-region: Yes`, `Log file validation: Enabled`, S3 delivery)                     |
| 09  | [09-cloudtrail-security-events.png](screenshots/09-cloudtrail-security-events.png)             | CloudTrail Event history (`AuthorizeSecurityGroupIngress`, `RunInstances`, `ConsoleLogin`, `CreateTrail`, `ActivateEmailContact`) |
| 10  | [10-aws-budgets-configuration.png](screenshots/10-aws-budgets-configuration.png)               | `enpm818n-team3-monthly-budget` (\$50.00 cap, \$8.12 used, \$45.07 forecast, `OK / Healthy`)                                      |
| 11  | [11-cost-explorer-daily-by-service.png](screenshots/11-cost-explorer-daily-by-service.png)     | Cost Explorer Daily Stacked Bar Chart + Service Breakdown (\$13.51 total across Nov 28–Dec 3)                                     |
