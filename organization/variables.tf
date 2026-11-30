variable "region" {
  type        = string
  default     = "us-east-2"
  description = "Approved workload region and home region for the existing Identity Center organization instance."
}
variable "account_emails" {
  type        = object({ security = string, hub = string, prod = string, stage = string })
  description = "Four unique unused account-owner email addresses supplied only in a local tfvars file."
  validation {
    condition     = length(distinct(values(var.account_emails))) == 4
    error_message = "Each AWS account needs its own email address."
  }
}
variable "audit_group_id" {
  type        = string
  description = "Existing IAM Identity Center group ID for the lab's read-only audit assignment."
}
