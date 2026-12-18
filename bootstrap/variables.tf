variable "aws_region" {
  description = "Region for the project. The plan uses us-east-2, where the portfolio bucket lives."
  type        = string
  default     = "us-east-2"
}

variable "alert_email" {
  description = "FILL IN: email address that gets the budget alerts."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget in USD. The build plan sets $10."
  type        = number
  default     = 10
}

variable "github_owner" {
  description = "FILL IN: your GitHub username (or org) that owns the repo."
  type        = string
}

variable "github_repo" {
  description = "Name of the GitHub repo."
  type        = string
  default     = "cloud-guardrails"
}

variable "github_owner_id" {
  description = "Numeric GitHub account ID of the owner. Newer repos send it in the OIDC subject (owner@id). Leave empty if not needed."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^[0-9]*$", var.github_owner_id))
    error_message = "github_owner_id must be digits only, or empty."
  }
}

variable "github_repo_id" {
  description = "Numeric GitHub repo ID. Newer repos send it in the OIDC subject (repo@id). Leave empty if not needed."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^[0-9]*$", var.github_repo_id))
    error_message = "github_repo_id must be digits only, or empty."
  }
}

variable "github_environment" {
  description = "GitHub environment that gates applies. Add yourself as a required reviewer on it."
  type        = string
  default     = "production"
}

variable "create_github_oidc_provider" {
  description = "Set to false if your account already has the GitHub OIDC provider (for example from the portfolio pipeline). An account can only have one per URL."
  type        = bool
  default     = true
}

variable "state_bucket_name" {
  description = "Optional override for the state bucket name. Leave empty to use cloud-guardrails-tfstate-<account id>."
  type        = string
  default     = ""
}
