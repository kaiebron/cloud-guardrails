resource "aws_guardduty_detector" "main" {
  #checkov:skip=CKV2_AWS_3:Single account, single region project; no AWS Organizations delegated admin for GuardDuty.
  enable = true
}

resource "aws_guardduty_detector_feature" "off" {
  for_each = toset([
    "EKS_AUDIT_LOGS",
    "EBS_MALWARE_PROTECTION",
    "RDS_LOGIN_EVENTS",
    "LAMBDA_NETWORK_LOGS",
    "RUNTIME_MONITORING",
  ])

  detector_id = aws_guardduty_detector.main.id
  name        = each.value
  status      = "DISABLED"
}