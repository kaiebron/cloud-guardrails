# Cloud Guardrails: the stack the pipeline deploys.
#
# Week 1 (now): empty on purpose. This proves the pipeline can sign in with OIDC,
#               read remote state and run a clean plan before anything real is added.
# Week 2 (done): GuardDuty, Security Hub (FSBP only) and AWS Config recording
#                S3 buckets and security groups, with three managed rules.
# Week 3: modules/respond -> EventBridge rules, Python fixer Lambdas, SNS email alerts.
#
# Rules for anything added here:
#   - Name resources with the "cloud-guardrails-" prefix (the deploy role is scoped to it).
#   - Every IAM role sets permissions_boundary = the bootstrap workload_boundary_arn output.

data "aws_caller_identity" "current" {}
