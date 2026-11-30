data "aws_secretsmanager_secret" "app_db" {
  name = "enpm818n-team3-app-db"
}

resource "aws_iam_role" "app" {
  name = "enpm818n-team3-app-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "app_db_secret" {
  name = "enpm818n-team3-read-app-db-secret"
  role = aws_iam_role.app.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = data.aws_secretsmanager_secret.app_db.arn
    }]
  })
}

resource "aws_iam_instance_profile" "app" {
  name = "enpm818n-team3-app-profile"
  role = aws_iam_role.app.name
}