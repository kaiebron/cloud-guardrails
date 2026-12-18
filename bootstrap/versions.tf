terraform {
  # 1.10+ is needed for S3-native state locking (use_lockfile)
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Step 3 in the README: after the first apply, uncomment this block,
  # fill in the bucket name from the outputs, and run
  # `terraform init -migrate-state` to move this stack's own state into S3.
  #
   backend "s3" {
    bucket       = "cloud-guardrails-tfstate-654822778682"
    key          = "cloud-guardrails/bootstrap.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "cloud-guardrails"
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
