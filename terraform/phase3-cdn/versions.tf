terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # same major version as the Phase 1/2 root
    }
  }
}

# CloudFront is a global service, but its ACM certificates and metrics live in us-east-1.
provider "aws" {
  region              = var.region
  allowed_account_ids = ["361769595099"] # same guard as the Phase 1/2 root

  default_tags {
    tags = {
      Project = "enpm818n"
      Team    = "team3"
      Phase   = "3"
      Owner   = var.owner
    }
  }
}
