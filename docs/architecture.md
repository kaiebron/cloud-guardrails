# Cloud Guardrails architecture

GitHub renders this diagram on the repo page. Solid boxes are built in week one;
dashed boxes arrive in weeks 2 and 3.

```mermaid
flowchart TB
  subgraph GH["GitHub Actions"]
    PR["Pull request<br/>fmt, validate, Checkov, plan"]
    MAIN["Merge to main<br/>you approve, then apply"]
  end

  subgraph AWS["AWS account, us-east-2"]
    direction TB
    subgraph W1["Week 1: set up safely"]
      BUDGET["Budget alert<br/>$10 a month"]
      STATE["S3 state bucket<br/>versioned, encrypted, lock file"]
      PLANROLE["Plan role<br/>read-only"]
      APPLYROLE["Apply role<br/>scoped, region-locked"]
      BOUNDARY["Permissions boundary<br/>caps every role the pipeline makes"]
    end
    subgraph W2["Week 2: detect"]
      GD["GuardDuty"]
      SH["Security Hub<br/>FSBP standard"]
      CFG["AWS Config<br/>public S3, open SSH, root keys"]
    end
    subgraph W3["Week 3: respond"]
      EB["EventBridge rules"]
      L1["Lambda: turn on S3<br/>Block Public Access"]
      L2["Lambda: remove<br/>open SSH rule"]
      SNS["SNS topic"]
    end
  end

  EMAIL(["Your email"])

  PR -- "OIDC token" --> PLANROLE
  MAIN -- "OIDC token" --> APPLYROLE
  PLANROLE -. "read state, take lock" .-> STATE
  APPLYROLE -- "read and write state" --> STATE
  APPLYROLE -- "creates" --> W2
  APPLYROLE -- "creates" --> W3
  BOUNDARY -. "limits" .-> L1
  BOUNDARY -. "limits" .-> L2
  BUDGET --> EMAIL
  GD --> EB
  CFG -- "noncompliant" --> EB
  GD --> SH
  CFG --> SH
  EB --> L1
  EB --> L2
  EB --> SNS
  L1 --> SNS
  L2 --> SNS
  SNS --> EMAIL

  classDef later stroke-dasharray: 5 5
  class GD,SH,CFG,EB,L1,L2,SNS later
```

## How a fix happens (week 3 onward)

1. Someone makes a bucket public or opens port 22 to `0.0.0.0/0`.
2. AWS Config marks the resource noncompliant; GuardDuty and Security Hub also record findings.
3. An EventBridge rule matches the compliance change and invokes the matching Lambda.
4. The Lambda fixes the resource using a role that can't exceed the permissions boundary.
5. SNS emails you what changed and when, which becomes the "time to fix" number for the README.

## Security choices worth mentioning in an interview

- **No long-lived keys.** GitHub gets 1-hour AWS credentials through OIDC.
- **Plan and apply are split.** Any pull request can plan with a read-only role. Only the approved `production` environment can apply.
- **The pipeline can't promote itself.** Its roles start with `gha-`, and it can only manage roles starting with `cloud-guardrails-`, which must carry the boundary.
- **Shift-left scanning.** Checkov blocks the PR before anything reaches AWS, and results show in the GitHub Security tab.
- **Cost control first.** The budget alert exists before any billable service is turned on.
