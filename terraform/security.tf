resource "aws_security_group" "alb" {
  name        = "enpm818n-team3-alb-sg"
  description = "HTTP access for the project load balancer"
  vpc_id      = aws_vpc.project.id
}

resource "aws_security_group" "app" {
  name        = "enpm818n-team3-app-sg"
  description = "HTTP from the load balancer and MySQL to RDS"
  vpc_id      = aws_vpc.project.id
}

resource "aws_security_group" "db" {
  name        = "enpm818n-team3-db-sg"
  description = "MySQL access from the application servers"
  vpc_id      = aws_vpc.project.id
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "129.2.89.243/32"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "app_to_db" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
}

resource "aws_vpc_security_group_ingress_rule" "db_from_app" {
  security_group_id            = aws_security_group.db.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
}


resource "aws_vpc_security_group_ingress_rule" "alb_admin_http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "72.83.106.251/32"
  description       = "enpm818n-team3-admin-https"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "alb_admin_https" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "72.83.106.251/32"
  description       = "enpm818n-team3-admin-https"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}
