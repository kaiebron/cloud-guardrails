output "state_bucket_name" {
  description = "Put this in infra/backend.hcl and in the bootstrap backend block."
  value       = aws_s3_bucket.state.bucket
}

output "plan_role_arn" {
  description = "Save as the GitHub repo variable AWS_PLAN_ROLE_ARN."
  value       = aws_iam_role.plan.arn
}

output "apply_role_arn" {
  description = "Save as the GitHub repo variable AWS_APPLY_ROLE_ARN."
  value       = aws_iam_role.apply.arn
}

output "workload_boundary_arn" {
  description = "Every role created in infra/ must set permissions_boundary to this."
  value       = aws_iam_policy.workload_boundary.arn
}

output "budget_name" {
  value = aws_budgets_budget.monthly.name
}
