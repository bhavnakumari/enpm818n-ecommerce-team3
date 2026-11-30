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
