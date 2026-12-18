output "account_id" {
  description = "Shows up in the first plan, which confirms the OIDC sign-in worked."
  value       = data.aws_caller_identity.current.account_id
}
