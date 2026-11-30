output "member_accounts" {
  value = { for name, account in aws_organizations_account.member : name => account.id }
}
