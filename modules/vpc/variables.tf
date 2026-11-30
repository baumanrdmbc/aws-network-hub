variable "name" { type = string }
variable "cidr" { type = string }
variable "az_ids" { type = list(string) }
variable "ami" { type = string }
variable "transit_gateway_id" { type = string }
variable "is_hub" { type = bool }
