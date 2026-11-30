# Run once from the management account of an existing all-features organization.
data "aws_organizations_organization" "current" {}
data "aws_ssoadmin_instances" "current" {}
resource "aws_ram_sharing_with_organization" "members" {}
resource "aws_organizations_organizational_unit" "lab" {
  name      = "Network Lab"
  parent_id = data.aws_organizations_organization.current.roots[0].id
}
locals {
  units = { security = "Security", hub = "Shared Services", prod = "Production", stage = "Staging" }
}
resource "aws_organizations_organizational_unit" "unit" {
  for_each  = local.units
  name      = each.value
  parent_id = aws_organizations_organizational_unit.lab.id
}
resource "aws_organizations_account" "member" {
  for_each  = local.units
  name      = "Network Lab - ${each.value}"
  email     = var.account_emails[each.key]
  parent_id = aws_organizations_organizational_unit.unit[each.key].id
  lifecycle { prevent_destroy = true }
}
resource "aws_organizations_policy" "guardrails" {
  name = "NetworkLabMemberGuardrails"
  type = "SERVICE_CONTROL_POLICY"
  content = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "RegionalWorkloads"
        Effect    = "Deny"
        NotAction = ["iam:*", "organizations:*", "route53:*", "cloudfront:*", "support:*", "billing:*", "budgets:*", "sts:*"]
        Resource  = "*"
        Condition = { StringNotEquals = { "aws:RequestedRegion" = var.region } }
      },
      {
        Sid       = "RestrictMemberRoot"
        Effect    = "Deny"
        Action    = "*"
        Resource  = "*"
        Condition = { ArnLike = { "aws:PrincipalArn" = "arn:aws:iam::*:root" } }
      }
    ]
  })
}
resource "aws_organizations_policy_attachment" "lab" {
  policy_id = aws_organizations_policy.guardrails.id
  target_id = aws_organizations_organizational_unit.lab.id
}
resource "aws_ssoadmin_permission_set" "audit" {
  name             = "NetworkLabAudit"
  instance_arn     = one(data.aws_ssoadmin_instances.current.arns)
  session_duration = "PT1H"
}
resource "aws_ssoadmin_managed_policy_attachment" "audit" {
  instance_arn       = aws_ssoadmin_permission_set.audit.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.audit.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/SecurityAudit"
}
resource "aws_ssoadmin_account_assignment" "audit" {
  for_each           = aws_organizations_account.member
  instance_arn       = aws_ssoadmin_permission_set.audit.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.audit.arn
  principal_id       = var.audit_group_id
  principal_type     = "GROUP"
  target_id          = each.value.id
  target_type        = "AWS_ACCOUNT"
  depends_on         = [aws_ssoadmin_managed_policy_attachment.audit]
}
