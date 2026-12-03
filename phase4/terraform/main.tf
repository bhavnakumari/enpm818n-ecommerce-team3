terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = var.allowed_account_ids

  default_tags {
    tags = {
      Project   = "enpm818n-team3-ecommerce"
      Phase     = "phase-4"
      ManagedBy = "terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

# Read-only discovery of existing Phase 1-2 resources (keeps Terraform state isolated)
data "aws_lb" "app" {
  name = var.alb_name
}

data "aws_autoscaling_group" "app" {
  name = var.asg_name
}

data "aws_db_instance" "app" {
  db_instance_identifier = var.rds_instance_id
}
