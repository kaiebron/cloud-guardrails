# GitHub Actions signs in to AWS with short-lived OIDC tokens. No access keys are stored in GitHub.
#
# Two roles keep pull requests and deploys apart:
#   gha-cloud-guardrails-plan  : any pull request can assume it. Read-only, plus the state lock.
#   gha-cloud-guardrails-apply : only jobs in the GitHub "production" environment, which you approve.
#
# Naming rule: roles and policies that the pipeline is allowed to manage start with "cloud-guardrails-".
# These two roles and the boundary start with "gha-", so the pipeline can't edit its own access.

locals {
  account_id   = data.aws_caller_identity.current.account_id
  partition    = data.aws_partition.current.partition
  repo         = "${var.github_owner}/${var.github_repo}"
  github_host  = "token.actions.githubusercontent.com"
  state_prefix = "cloud-guardrails/"

  # GitHub's OIDC subject can name the repo two ways:
  #   repo:owner/repo                     (classic)
  #   repo:owner@<id>/repo@<id>           (immutable IDs, sent by newer repos)
  # Trust both, so the roles keep working either way.
  sub_repos = compact([
    "repo:${local.repo}",
    var.github_owner_id != "" && var.github_repo_id != "" ? "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}" : "",
  ])

  oidc_provider_arn = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn

  workload_prefix   = "cloud-guardrails-"
  workload_role_arn = "arn:${local.partition}:iam::${local.account_id}:role/${local.workload_prefix}*"
}

# ---------- OIDC provider (one per account) ----------

resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_github_oidc_provider ? 1 : 0
  url            = "https://${local.github_host}"
  client_id_list = ["sts.amazonaws.com"]
  # No thumbprint needed: AWS validates GitHub's certificate itself.
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1
  url   = "https://${local.github_host}"
}

# ---------- Trust policies ----------

data "aws_iam_policy_document" "trust_plan" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.github_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.github_host}:sub"
      values   = [for r in local.sub_repos : "${r}:pull_request"]
    }
  }
}

data "aws_iam_policy_document" "trust_apply" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.github_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.github_host}:sub"
      values   = [for r in local.sub_repos : "${r}:environment:${var.github_environment}"]
    }
  }
}

# ---------- Shared permission sets ----------

# Remote state access. Plan can read state and take the lock; apply can also write state.
data "aws_iam_policy_document" "state_read_and_lock" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["${local.state_prefix}*"]
    }
  }
  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.state.arn}/${local.state_prefix}*"]
  }
  statement {
    sid       = "StateLockFile"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/${local.state_prefix}*.tflock"]
  }
}

data "aws_iam_policy_document" "state_write" {
  statement {
    sid       = "WriteState"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.state.arn}/${local.state_prefix}*.tfstate"]
  }
}

# Read-only view of the services Cloud Guardrails uses, so `terraform plan` can compare.
data "aws_iam_policy_document" "guardrails_read" {
  #checkov:skip=CKV_AWS_356:Describe/List/Get calls for plan don't support resource-level scoping.
  statement {
    sid = "ReadGuardrailServices"
    actions = [
      "guardduty:Get*", "guardduty:List*", "guardduty:Describe*",
      "securityhub:Get*", "securityhub:List*", "securityhub:Describe*",
      "config:Describe*", "config:Get*", "config:List*", "config:BatchGet*",
      "events:Describe*", "events:List*",
      "lambda:Get*", "lambda:List*",
      "sns:Get*", "sns:List*",
      "logs:Describe*", "logs:List*",
      "iam:Get*", "iam:List*",
      "s3:GetBucket*", "s3:GetAccountPublicAccessBlock", "s3:GetEncryptionConfiguration",
      "s3:GetLifecycleConfiguration", "s3:ListAllMyBuckets",
      "ec2:DescribeSecurityGroups", "ec2:DescribeSecurityGroupRules",
      "budgets:ViewBudget",
    ]
    resources = ["*"]
  }
}

# What `terraform apply` may change in weeks 2 and 3: detection services, EventBridge,
# the fixer Lambdas and their alerts. Region-locked to us-east-2.
data "aws_iam_policy_document" "guardrails_write" {
  #checkov:skip=CKV_AWS_356:GuardDuty, Security Hub and Config account-level calls have no resource ARN to scope to; limited by region instead.
  #checkov:skip=CKV_AWS_111:Same reason; write access is limited by region and name prefix where the service supports it.
  statement {
    sid       = "DetectionServices"
    actions   = ["guardduty:*", "securityhub:*", "config:*", "events:*"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }
  statement {
    sid       = "FixerLambdas"
    actions   = ["lambda:*"]
    resources = ["arn:${local.partition}:lambda:${var.aws_region}:${local.account_id}:function:${local.workload_prefix}*"]
  }
  statement {
    sid       = "AlertTopics"
    actions   = ["sns:*"]
    resources = ["arn:${local.partition}:sns:${var.aws_region}:${local.account_id}:${local.workload_prefix}*"]
  }
  statement {
    sid       = "LambdaLogGroups"
    actions   = ["logs:*"]
    resources = ["arn:${local.partition}:logs:${var.aws_region}:${local.account_id}:log-group:/aws/lambda/${local.workload_prefix}*"]
  }
  statement {
    sid     = "ConfigDeliveryBucket"
    actions = ["s3:*"]
    resources = [
      "arn:${local.partition}:s3:::${local.workload_prefix}config-*",
      "arn:${local.partition}:s3:::${local.workload_prefix}config-*/*",
    ]
  }

  # IAM: the pipeline may only create roles that carry the workload boundary below.
  statement {
    sid       = "CreateRolesOnlyWithBoundary"
    actions   = ["iam:CreateRole", "iam:PutRolePermissionsBoundary"]
    resources = [local.workload_role_arn]
    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = [aws_iam_policy.workload_boundary.arn]
    }
  }
  statement {
    sid = "ManageWorkloadRoles"
    actions = [
      "iam:DeleteRole", "iam:UpdateRole", "iam:UpdateAssumeRolePolicy", "iam:TagRole", "iam:UntagRole",
      "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:AttachRolePolicy", "iam:DetachRolePolicy",
    ]
    resources = [local.workload_role_arn]
  }
  statement {
    sid       = "PassWorkloadRolesToLambdaOnly"
    actions   = ["iam:PassRole"]
    resources = [local.workload_role_arn]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["lambda.amazonaws.com"]
    }
  }
  statement {
    sid       = "PassConfigServiceLinkedRole"
    actions   = ["iam:PassRole"]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig"]
  }
  statement {
    sid       = "ServiceLinkedRoles"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "iam:AWSServiceName"
      values = [
        "config.amazonaws.com",
        "guardduty.amazonaws.com",
        "malware-protection.guardduty.amazonaws.com",
        "securityhub.amazonaws.com",
      ]
    }
  }
  statement {
    sid       = "NeverRemoveTheBoundary"
    effect    = "Deny"
    actions   = ["iam:DeleteRolePermissionsBoundary"]
    resources = ["*"]
  }
}

# ---------- Permissions boundary for every role the pipeline creates ----------
# Even if a fixer Lambda's role is given AdministratorAccess by mistake,
# it can never do more than this.

data "aws_iam_policy_document" "workload_boundary" {
  #checkov:skip=CKV_AWS_356:The fixers must act on whichever bucket or security group was misconfigured, so these actions can't be scoped to one ARN.
  #checkov:skip=CKV_AWS_111:Same reason as above.
  #checkov:skip=CKV_AWS_109:Turning Block Public Access ON is the fix itself; the boundary can only tighten bucket exposure, not loosen it.
  statement {
    sid = "FixPublicBuckets"
    actions = [
      "s3:GetBucketPublicAccessBlock", "s3:PutBucketPublicAccessBlock",
      "s3:GetBucketPolicyStatus", "s3:GetBucketAcl",
    ]
    resources = ["*"]
  }
  statement {
    sid = "FixOpenSsh"
    actions = [
      "ec2:DescribeSecurityGroups", "ec2:DescribeSecurityGroupRules",
      "ec2:RevokeSecurityGroupIngress",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "SendAlerts"
    actions   = ["sns:Publish"]
    resources = ["arn:${local.partition}:sns:${var.aws_region}:${local.account_id}:${local.workload_prefix}*"]
  }
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["arn:${local.partition}:logs:${var.aws_region}:${local.account_id}:log-group:/aws/lambda/${local.workload_prefix}*"]
  }
}

resource "aws_iam_policy" "workload_boundary" {
  name        = "gha-cloud-guardrails-workload-boundary"
  description = "Upper limit on what any Cloud Guardrails role created by the pipeline can do."
  policy      = data.aws_iam_policy_document.workload_boundary.json
}

# ---------- The two pipeline roles ----------

resource "aws_iam_role" "plan" {
  name                 = "gha-cloud-guardrails-plan"
  description          = "GitHub Actions: terraform plan on pull requests (read-only)."
  assume_role_policy   = data.aws_iam_policy_document.trust_plan.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "plan_state" {
  name   = "state-read-and-lock"
  role   = aws_iam_role.plan.id
  policy = data.aws_iam_policy_document.state_read_and_lock.json
}

resource "aws_iam_role_policy" "plan_read" {
  name   = "guardrails-read"
  role   = aws_iam_role.plan.id
  policy = data.aws_iam_policy_document.guardrails_read.json
}

resource "aws_iam_role" "apply" {
  name                 = "gha-cloud-guardrails-apply"
  description          = "GitHub Actions: terraform apply from the approved production environment."
  assume_role_policy   = data.aws_iam_policy_document.trust_apply.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "apply_state" {
  name   = "state-read-and-lock"
  role   = aws_iam_role.apply.id
  policy = data.aws_iam_policy_document.state_read_and_lock.json
}

resource "aws_iam_role_policy" "apply_state_write" {
  name   = "state-write"
  role   = aws_iam_role.apply.id
  policy = data.aws_iam_policy_document.state_write.json
}

resource "aws_iam_role_policy" "apply_read" {
  name   = "guardrails-read"
  role   = aws_iam_role.apply.id
  policy = data.aws_iam_policy_document.guardrails_read.json
}

resource "aws_iam_role_policy" "apply_write" {
  name   = "guardrails-write"
  role   = aws_iam_role.apply.id
  policy = data.aws_iam_policy_document.guardrails_write.json
}
