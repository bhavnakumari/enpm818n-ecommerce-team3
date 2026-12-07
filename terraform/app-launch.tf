resource "aws_launch_template" "app" {
  name          = "enpm818n-team3-storefront"
  image_id      = "ami-038c7351450873d59"
  instance_type = "t3.micro"
  key_name      = var.enable_phase4_bastion_ssh ? aws_key_pair.builder.key_name : null

  iam_instance_profile {
    name = aws_iam_instance_profile.app.name
  }

  network_interfaces {
    device_index                = 0
    associate_public_ip_address = false
    delete_on_termination       = true
    security_groups             = [aws_security_group.app.id]
  }

  metadata_options {
    http_tokens = "required"
  }

  user_data = base64encode(templatefile("${path.module}/app-bootstrap.sh.tftpl", {
    db_host    = aws_db_instance.project.address
    secret_arn = data.aws_secretsmanager_secret.app_db.arn
  }))

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name = "enpm818n-team3-storefront"
    }
  }
}