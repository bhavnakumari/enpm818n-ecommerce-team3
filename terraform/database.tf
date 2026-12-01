
resource "aws_db_subnet_group" "project" {
  name        = "enpm818n-team3-db-subnets"
  description = "Private subnets for the Team 3 MySQL database"

  subnet_ids = [
    aws_subnet.project["private-a"].id,
    aws_subnet.project["private-b"].id,
  ]

  tags = {
    Name = "enpm818n-team3-db-subnets"
  }
}

# Require encrypted TLS connections to the MySQL database.
resource "aws_db_parameter_group" "tls" {
  name        = "enpm818n-team3-mysql84-tls"
  family      = "mysql8.4"
  description = "TLS"

  parameter {
    name         = "require_secure_transport"
    value        = "1"
    apply_method = "immediate"
  }

  tags = {
    Name = "enpm818n-team3-mysql84-tls"
  }
}

resource "aws_db_instance" "project" {
  identifier     = "enpm818n-team3-mysql"
  engine         = "mysql"
  engine_version = "8.4"
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name                     = "ecommerce_1"
  username                    = "ecommerce_admin"
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.project.name
  parameter_group_name   = aws_db_parameter_group.tls.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = true

  backup_retention_period   = 1
  skip_final_snapshot       = false
  final_snapshot_identifier = "enpm818n-team3-mysql-final"

  tags = {
    Name = "enpm818n-team3-mysql"
  }
}
