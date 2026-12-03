# enpm818n-ecommerce-team3
Final Project of ENPM - Cloud Computing

## Phase 1 — AWS infrastructure and storefront

Team 3 deployed the PHP storefront in US East (N. Virginia), `us-east-1`.
An internet-facing Application Load Balancer forwards traffic to Ubuntu EC2
instances in private subnets across two Availability Zones. The Auto Scaling
group launches instances from a custom AMI with Apache, PHP, and `stress-ng`.
It starts with one instance and can scale up to three.

The storefront uses private Multi-AZ RDS for MySQL 8.4 with KMS encryption at
rest and certificate-verified TLS in transit. At startup, EC2 retrieves the
application database credentials through a private Secrets Manager endpoint.

### Verification

- The storefront and product details loaded through the ALB.
- The cleaned seed supplied four products. A disposable customer account
  verified create, read, update, and delete through the storefront.
- The request-volume alarm triggered a scale-out from one to two instances.
  Both targets became healthy in separate Availability Zones. The group
  returned to one instance after traffic dropped.
- The CPU-based scale-out policy was configured. The observed scale-out
  used the ALB request-volume policy.

### Deployment notes

Terraform configuration is in `terraform/`. The launch template references
the custom AMI built for this project and an existing Secrets Manager secret
named `enpm818n-team3-app-db`. The RDS schema and catalog were initialized
using `starter-app/Database/ecommerce_seed.sql`.

The current deployment uses local Terraform state. Coordinate infrastructure
changes with the person who holds that state. Keep state files, private SSH
keys, and database credentials out of Git.

## Phase 4 — Testing, monitoring, and cost optimization

Phase 4 adds stress testing, centralized CloudWatch monitoring, CloudTrail
security event logging, AWS Budgets alerting, and Cost Explorer analysis while
preserving the existing Phase 1–2 local Terraform state workflow.

### Impact on existing repository files (important for teammates)

Most Phase 4 assets live in isolated directories (`phase4/` and `docs/phase4/`)
with an **independent Terraform state** in `phase4/terraform/`. Only the
following root files were modified or added to connect Phase 4 cleanly:

| File | Change | Live Impact & Action Needed |
| :--- | :--- | :--- |
| `terraform/autoscaling.tf` | Modified — added 1-minute `enabled_metrics` (`GroupDesiredCapacity`, `GroupInServiceInstances`, `GroupMinSize`, `GroupMaxSize`) | Non-disruptive; **root local-state holder should run `terraform apply`** so ASG instance scaling graphs appear on the CloudWatch Dashboard. |
| `terraform/phase4-testing-access.tf` | Added — isolated file defining `enable_phase4_bastion_ssh` (default `false`) and `phase4_tester_cidrs` (default `[]`) | **Zero live impact by default** (existing `terraform/security.tf` is untouched). Root state holder temporarily enables during test windows and sets back to `false` afterward. |
| `terraform/app-launch.tf` | Modified — added conditional `key_name = var.enable_phase4_bastion_ssh ? aws_key_pair.builder.key_name : null` | **Zero live impact by default** (`key_name` stays `null` unless `enable_phase4_bastion_ssh = true`). |
| `.gitignore` | Modified — ignores `phase4/outputs/` and `*.jtl` | Keeps generated JMeter reports and raw Cost Explorer JSON exports out of Git. |
| `README.md` | Modified — added this Phase 4 overview section | Documentation only. |

### Phase 4 components

- **Independent Terraform module (`phase4/terraform/`)**: uses read-only AWS
  data sources to discover `enpm818n-team3-alb`,
  `enpm818n-team3-storefront-asg`, and `enpm818n-team3-mysql`, and provisions:
  - CloudWatch Dashboard: `enpm818n-team3-monitoring-dashboard` (EC2 CPU, ASG
    capacity, ALB request count, 5XX error rate, latency, RDS performance, WAF
    allow/block metrics, and system alarms)
  - Multi-region CloudTrail: `enpm818n-team3-cloudtrail` with encrypted private
    S3 bucket `enpm818n-team3-cloudtrail-logs-361769595099`
  - AWS Budget: `enpm818n-team3-monthly-budget` (80% actual and 100% forecasted
    email alerts)
- **Load-test plan (`phase4/load-testing/`)**: Apache JMeter plan
  (`enpm818n-load-test.jmx`).
- **All Phase 4 scripts (`phase4/scripts/`)**: `run_jmeter.sh`,
  `run_cpu_stress.sh`, `run_rds_stress.sh`, `verify_monitoring.sh`, and
  `export_cost_report.sh`.
- **Documentation & evidence**: See [phase4/README.md](phase4/README.md) for
  step-by-step execution instructions and
  [docs/phase4/README.md](docs/phase4/README.md) for the full change log, test
  methodology, cost optimization analysis, and screenshot index.

