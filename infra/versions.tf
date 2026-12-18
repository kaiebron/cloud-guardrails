terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Partial config: the bucket name lives in backend.hcl (copy backend.hcl.example).
  # `terraform init -backend-config=backend.hcl`
  backend "s3" {
    key          = "cloud-guardrails/infra.tfstate"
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
      Stack     = "infra"
    }
  }
}
