# Phase 4 — Testing, Monitoring, and Cost Optimization

This directory contains the standalone Terraform module, Apache JMeter load-test
plan, and shell scripts for **Phase 4** of the ENPM818N Team 3 e-commerce
project.

For the complete repository change log, test results template, Team 3 cost
optimization analysis, and screenshot index, see
[docs/phase4/README.md](../docs/phase4/README.md).

## Directory Structure

```text
phase4/
├── README.md                          # This operational runbook
├── terraform/                         # Independent Terraform root module (isolated state)
│   ├── main.tf                        # AWS provider (~> 6.0) + read-only data sources
│   ├── variables.tf                   # Team 3 defaults + optional Phase 3 alarm hook
│   ├── cloudwatch_dashboard.tf        # CloudWatch Dashboard (EC2, ASG, ALB, RDS, WAF, Alarms)
│   ├── cloudtrail.tf                  # Multi-region CloudTrail + encrypted private S3 bucket
│   ├── budgets.tf                     # Monthly AWS Budget (80% actual, 100% forecasted)
│   ├── outputs.tf                     # Dashboard URL, Trail ARN, Bucket, discovered endpoints
│   └── terraform.tfvars.example       # Variable template (copy to terraform.tfvars)
├── load-testing/
│   └── enpm818n-load-test.jmx         # Apache JMeter multi-page storefront test plan
└── scripts/                           # All Phase 4 executable shell scripts in one folder
    ├── run_jmeter.sh                  # Non-GUI JMeter runner (safe and burst modes)
    ├── run_cpu_stress.sh              # 900s stress-ng CPU test for private ASG instances
    ├── run_rds_stress.sh              # TLS-verified read-only heavy query benchmark for RDS
    ├── verify_monitoring.sh           # Verify ASG metrics, Alarms, and CloudTrail events
    └── export_cost_report.sh          # Export Cost Explorer breakdowns and SP/RI guidance
```

## Impact on Existing Files & Required Root Terraform Coordination

Because the root `terraform/` directory uses a **local Terraform state**,
`phase4/terraform/` maintains a completely separate state and discovers existing
Phase 1–2 resources (`enpm818n-team3-alb`, `enpm818n-team3-storefront-asg`,
`enpm818n-team3-mysql`) via read-only `data` sources.

The table below documents every modification or addition made outside `phase4/`
so the root local-state holder can review and apply them safely:

| File Outside `phase4/` | Change Type | What Changed | Live Impact & Required Action |
| :--- | :--- | :--- | :--- |
| `terraform/autoscaling.tf` | Modified | Added `metrics_granularity = "1Minute"` and `enabled_metrics` (`GroupDesiredCapacity`, `GroupInServiceInstances`, `GroupMinSize`, `GroupMaxSize`). | **Non-disruptive.** Root state holder should apply once so CloudWatch receives ASG instance counts without state drift. |
| `terraform/phase4-testing-access.tf` | Added (isolated) | Added two toggle variables: `enable_phase4_bastion_ssh` (default `false`) for temporary `builder-sg -> app-sg` SSH (TCP 22), and `phase4_tester_cidrs` (default `[]`) for temporary tester HTTPS access on `alb-sg`. | **Zero live impact by default.** Leaves `terraform/security.tf` untouched. Root state holder turns on only during testing and reverts to `false` afterward (or removes this single file if switching to SSM/no-SSH). |
| `terraform/app-launch.tf` | Modified | Added conditional `key_name = var.enable_phase4_bastion_ssh ? aws_key_pair.builder.key_name : null`. | **Zero live impact by default** (`key_name` remains `null` while disabled). When enabled for testing, refresh/replace a storefront instance so the key takes effect. |
| `.gitignore` | Modified | Added `phase4/outputs/` and `*.jtl`. | Prevents generated JMeter HTML reports, `.jtl` logs, and Cost Explorer JSON outputs from being committed to Git. |
| `README.md` | Modified | Added a Phase 4 summary and existing-file impact table. | Documentation only. |

## Execution Order

### 1. Deploy Phase 4 Monitoring, CloudTrail, and Budget (Independent State)

```bash
cd phase4/terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars and set your team's alert_emails (and optional extra_alarm_arns after Phase 3)
terraform init
terraform validate
terraform plan
terraform apply
```

### 2. Enable/Verify Monitoring & CloudTrail Audit Events

```bash
bash phase4/scripts/verify_monitoring.sh
```

This verifies 1-minute ASG group metrics, prints `enpm818n-*` CloudWatch alarm
states, checks CloudTrail `IsLogging`, and queries recent security events
(`AuthorizeSecurityGroupIngress`, `RunInstances`, `ConsoleLogin`).

### 3. Run Stress Tests

#### A. Storefront Traffic Load Test (Apache JMeter, Non-GUI)

Ensure your tester IP can reach HTTPS on the ALB (either via
`phase4_tester_cidrs` in `terraform/phase4-testing-access.tf` or once public
access / CloudFront is enabled in Phase 3).

```bash
# Default 'safe' mode: 300 req/min (~1,500 req/5 min) stays below WAF rate limit (2,000 req/5 min)
# while exceeding enpm818n-custom-team3-requests-high (>60 req/min per target).
bash phase4/scripts/run_jmeter.sh safe enpm818n-team3.click

# Optional 'burst' mode: high-concurrency traffic (also exercises WAF HTTP 403 rate limiting)
bash phase4/scripts/run_jmeter.sh burst enpm818n-team3.click
```

Generated `.jtl` files and HTML dashboards are written to
`phase4/outputs/jmeter/` (git-ignored).

#### B. EC2 CPU Stress Test (`stress-ng` via Temporary Builder Bastion)

1. Coordinate with the root Terraform state holder to temporarily enable bastion
   access during the test window:
   ```bash
   cd terraform
   terraform apply -var="enable_phase4_bastion_ssh=true"
   ```
   *(Start an instance refresh or recycle one storefront instance so the updated
   launch template `key_name` takes effect.)*
2. SSH to `enpm818n-team3-ami-builder` using agent forwarding (`ssh -A`), copy
   `phase4/scripts/run_cpu_stress.sh` to a private storefront instance, and run:
   ```bash
   bash run_cpu_stress.sh 85 900s
   ```
   A 900-second (15-minute) run reliably spans two consecutive 300-second
   evaluation periods of `enpm818n-cpu-team3-high` (>60%) without starving
   Apache `/health.php` checks.
3. Observe scale-out (`1 -> 2 -> 3`) and post-test scale-in on the CloudWatch
   Dashboard and EC2 Auto Scaling Activity tab.
4. Immediately disable temporary bastion SSH after testing:
   ```bash
   cd terraform
   terraform apply -var="enable_phase4_bastion_ssh=false"
   ```

#### C. RDS MySQL Heavy Query Test (`mysqlslap` over Mandatory TLS)

Copy `phase4/scripts/run_rds_stress.sh` to **`enpm818n-team3-ami-builder`**
(located in `public-a` with `app-sg` already permitted to reach
`enpm818n-team3-mysql:3306`) and run:

```bash
# Option 1: auto-discover RDS endpoint and credentials from AWS CLI / Secrets Manager
bash run_rds_stress.sh

# Option 2: pass credentials via environment variables (never commit passwords to Git)
export RDS_HOST="<enpm818n-team3-mysql-endpoint>"
export RDS_USER="<db-username>"
export RDS_PASS="<db-password>"
bash run_rds_stress.sh
```

The script enforces `--ssl-mode=VERIFY_CA` (using
`/etc/ssl/certs/enpm818n-rds-ca.pem` when present) and `--no-drop` with
read-only `SELECT` queries so seeded tables in `ecommerce_1` remain unmodified.

### 4. Export Cost Explorer Data

Make sure AWS Cost Explorer has been enabled on account `361769595099` for at
least 24 hours, then run:

```bash
bash phase4/scripts/export_cost_report.sh
```

Raw JSON outputs are written to `phase4/outputs/cost_explorer/` (git-ignored)
for inclusion in the final project report.

### 5. Clean Up Phase 4 Resources

Because Phase 4 uses an independent Terraform state, tearing down Phase 4
monitoring/audit/budget resources will not affect Phase 1–3 infrastructure:

```bash
cd phase4/terraform
terraform destroy
```
