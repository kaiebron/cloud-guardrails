# Cloud Guardrails

Event-driven AWS guardrails, written in Terraform: detect common misconfigurations
(public S3 buckets, SSH open to the internet, root access keys) and fix them automatically,
deployed through GitHub Actions with security scanning on every pull request.

> Status: > Status: week 2 of 4. Detection is live: GuardDuty, Security Hub (FSBP), and three AWS Config rules.
> See [docs/architecture.md](docs/architecture.md) for the full diagram.

## Layout

| Path | What it is | Applied by |
|---|---|---|
| `bootstrap/` | Budget alert, Terraform state bucket, GitHub OIDC roles, permissions boundary | You, once, from your laptop |
| `infra/` | The guardrails themselves (empty in week 1) | GitHub Actions |
| `.github/workflows/terraform.yml` | fmt, validate, Checkov, plan on PRs; approved apply on main | GitHub |
| `.checkov.yaml` | Scanner settings. Per-resource skips live in the code with a reason | |
| `.github/dependabot.yml` | Weekly update PRs for actions and the AWS provider | GitHub |

## Setup, in order

Needs Terraform 1.10 or newer and AWS CLI credentials for an admin user or SSO session in your account.

**1. Budget alert first**
```bash
cd bootstrap
cp terraform.tfvars.example terraform.tfvars   # fill in alert_email and github_owner
terraform init
terraform apply -target=aws_budgets_budget.monthly
```

**2. The rest of bootstrap**
If your portfolio pipeline already created the GitHub OIDC provider, set
`create_github_oidc_provider = false` in `terraform.tfvars`. Then:
```bash
terraform plan    # read it before applying
terraform apply
terraform output
```

**3. Move bootstrap's own state into S3**
Uncomment the `backend "s3"` block in `bootstrap/versions.tf`, paste the
`state_bucket_name` output into it, then:
```bash
terraform init -migrate-state
```

**4. Connect GitHub**
In the repo's Settings:
- Variables (Actions): `AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN`, `TF_STATE_BUCKET` from the outputs.
- Environments: create `production` and add yourself as a required reviewer.
- Branch protection on `main`: require the `fmt, validate, checkov` and `plan (read-only)` checks.

**5. First pull request**
Open a PR that touches anything in `infra/`. The plan should show your account ID as an output,
which proves the OIDC sign-in and remote state work. Merge it, approve the `production`
deployment, and the apply job runs.

## Local work on infra/
```bash
cd infra
cp backend.hcl.example backend.hcl   # paste the bucket name
terraform init -backend-config=backend.hcl
terraform plan
```

## Cost
Budget, IAM, OIDC and the state bucket are free or a few cents a month.
Weeks 2 and 3 add GuardDuty, Security Hub and Config; run `terraform destroy` in `infra/` after the demo.

## Before making the repo public
- Pin each action to a full commit SHA (Dependabot keeps them current).
- Double-check no `terraform.tfvars`, `backend.hcl` or state files are committed.
