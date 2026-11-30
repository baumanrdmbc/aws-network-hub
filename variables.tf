variable "region" {
  type    = string
  default = "us-east-2"
}
variable "profiles" {
  description = "CLI profiles used by Terraform and the live verifier. Null inherits the calling environment."
  type        = object({ hub = optional(string), prod = optional(string), stage = optional(string) })
  default     = {}
}
variable "omit_prod_return_route" {
  description = "Controlled return-path fault for the troubleshooting exercise."
  type        = bool
  default     = false
}
variable "multi_account" {
  description = "Share the hub with production and staging accounts in the same AWS Organization."
  type        = bool
  default     = false
}
