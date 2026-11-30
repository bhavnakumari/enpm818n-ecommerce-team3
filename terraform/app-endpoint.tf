resource "aws_security_group" "secrets_endpoint" {
  name        = "enpm818n-team3-secrets-endpoint-sg"
  description = "HTTPS from storefront instances to Secrets Manager"
  vpc_id      = aws_vpc.project.id
}

resource "aws_vpc_security_group_ingress_rule" "secrets_from_app" {
  security_group_id            = aws_security_group.secrets_endpoint.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_egress_rule" "app_to_secrets" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.secrets_endpoint.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_endpoint" "secretsmanager" {
  vpc_id              = aws_vpc.project.id
  service_name        = "com.amazonaws.us-east-1.secretsmanager"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  security_group_ids  = [aws_security_group.secrets_endpoint.id]

  subnet_ids = [
    aws_subnet.project["private-a"].id,
    aws_subnet.project["private-b"].id,
  ]

  tags = {
    Name = "enpm818n-team3-secrets-endpoint"
  }
}