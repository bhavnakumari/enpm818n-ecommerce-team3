# Optional Phase 4 load-testing access hooks (disabled by default).
# Kept isolated from security.tf so the state holder can toggle temporary
# testing access on before tests and off immediately afterward, or swap
# to another access mechanism (such as SSM Session Manager) without
# modifying Phase 1/2 security rules.

variable "enable_phase4_bastion_ssh" {
  description = "Temporarily allow SSH from the AMI builder instance to private storefront instances for stress-ng CPU load testing."
  type        = bool
  default     = false
}

variable "phase4_tester_cidrs" {
  description = "Optional list of IPv4 CIDRs (e.g. [\"203.0.113.10/32\"]) allowed to send HTTPS traffic to the ALB during Phase 4 JMeter testing."
  type        = list(string)
  default     = []
}

resource "aws_vpc_security_group_egress_rule" "builder_to_app_ssh" {
  count = var.enable_phase4_bastion_ssh ? 1 : 0

  security_group_id            = aws_security_group.builder.id
  referenced_security_group_id = aws_security_group.app.id
  description                  = "Temporary Phase 4 SSH from builder bastion to storefront instances"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_ingress_rule" "app_ssh_from_builder" {
  count = var.enable_phase4_bastion_ssh ? 1 : 0

  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.builder.id
  description                  = "Temporary Phase 4 SSH from builder bastion for stress-ng testing"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_ingress_rule" "alb_phase4_tester_https" {
  for_each = toset(var.phase4_tester_cidrs)

  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = each.value
  description       = "Temporary Phase 4 HTTPS access for JMeter load testing"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}
