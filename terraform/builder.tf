resource "aws_key_pair" "builder" {
  key_name   = "enpm818n-team3-builder"
  public_key = trimspace(file("${path.module}/enpm818n-team3-builder.pub"))
}

resource "aws_security_group" "builder" {
  name        = "enpm818n-team3-builder-sg"
  description = "SSH and package downloads for the temporary AMI builder"
  vpc_id      = aws_vpc.project.id
}

resource "aws_vpc_security_group_ingress_rule" "builder_ssh" {
  security_group_id = aws_security_group.builder.id
  cidr_ipv4         = "129.2.89.243/32"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

resource "aws_vpc_security_group_egress_rule" "builder_web" {
  for_each = {
    http  = 80
    https = 443
  }

  security_group_id = aws_security_group.builder.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
}

resource "aws_instance" "builder" {
  ami                         = "ami-0b9493369813fed42"
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.project["public-a"].id
  associate_public_ip_address = true
  key_name                    = aws_key_pair.builder.key_name

  vpc_security_group_ids = [
    aws_security_group.builder.id,
    aws_security_group.app.id,
  ]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 12
    encrypted   = true
  }

  tags = {
    Name = "enpm818n-team3-ami-builder"
  }
  lifecycle {
    ignore_changes = [associate_public_ip_address]
  }
}