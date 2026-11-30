# Hub owns the transit route tables. Spokes own their VPC routes.
provider "aws" {

  region  = var.region
  profile = var.profiles.hub
  default_tags { tags = { Project = "aws-network-hub", Environment = "lab" } }
}
data "aws_caller_identity" "hub" {}
provider "aws" {
  alias   = "prod"
  region  = var.region
  profile = var.profiles.prod
  default_tags { tags = { Project = "aws-network-hub", Environment = "lab" } }
}
data "aws_caller_identity" "prod" { provider = aws.prod }
provider "aws" {
  alias   = "stage"
  region  = var.region
  profile = var.profiles.stage
  default_tags { tags = { Project = "aws-network-hub", Environment = "lab" } }
}
data "aws_caller_identity" "stage" { provider = aws.stage }
data "aws_availability_zones" "regional" {
  state = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}
data "aws_ssm_parameter" "ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}
locals {
  zones    = slice(sort(data.aws_availability_zones.regional.zone_ids), 0, 2)
  accounts = { hub = data.aws_caller_identity.hub.account_id, prod = data.aws_caller_identity.prod.account_id, stage = data.aws_caller_identity.stage.account_id }
  cidrs    = { hub = "10.40.0.0/16", prod = "10.41.0.0/16", stage = "10.42.0.0/16" }
}
resource "aws_ec2_transit_gateway" "hub" {
  description                     = "Network lab routing hub"
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  auto_accept_shared_attachments  = "enable"
  tags                            = { Name = "lab-hub" }
  lifecycle {
    precondition {
      condition     = length(distinct(values(local.accounts))) == (var.multi_account ? 3 : 1)
      error_message = "Use three distinct sandbox accounts in multi-account mode, or one account for all three profiles in single-account mode."
    }
  }
}
resource "aws_ram_resource_share" "network" {
  count                     = var.multi_account ? 1 : 0
  name                      = "lab-network-hub"
  allow_external_principals = false
}
resource "aws_ram_resource_association" "gateway" {
  count              = var.multi_account ? 1 : 0
  resource_arn       = aws_ec2_transit_gateway.hub.arn
  resource_share_arn = aws_ram_resource_share.network[0].arn
}
resource "aws_ram_principal_association" "spokes" {
  for_each           = var.multi_account ? toset(["prod", "stage"]) : toset([])
  principal          = local.accounts[each.key]
  resource_share_arn = aws_ram_resource_share.network[0].arn
}
module "hub" {
  source = "./modules/vpc"

  name               = "hub"
  cidr               = local.cidrs.hub
  az_ids             = local.zones
  ami                = data.aws_ssm_parameter.ami.value
  transit_gateway_id = aws_ec2_transit_gateway.hub.id
  is_hub             = true

}
module "prod" {
  source             = "./modules/vpc"
  providers          = { aws = aws.prod }
  name               = "prod"
  cidr               = local.cidrs.prod
  az_ids             = local.zones
  ami                = data.aws_ssm_parameter.ami.value
  transit_gateway_id = aws_ec2_transit_gateway.hub.id
  is_hub             = false
  depends_on         = [aws_ram_resource_association.gateway, aws_ram_principal_association.spokes]
}
module "stage" {
  source             = "./modules/vpc"
  providers          = { aws = aws.stage }
  name               = "stage"
  cidr               = local.cidrs.stage
  az_ids             = local.zones
  ami                = data.aws_ssm_parameter.ami.value
  transit_gateway_id = aws_ec2_transit_gateway.hub.id
  is_hub             = false
  depends_on         = [aws_ram_resource_association.gateway, aws_ram_principal_association.spokes]
}
locals {
  attachments = { hub = module.hub.attachment, prod = module.prod.attachment, stage = module.stage.attachment }
}
resource "aws_ec2_transit_gateway_route_table" "ingress" {
  for_each           = local.cidrs
  transit_gateway_id = aws_ec2_transit_gateway.hub.id
  tags               = { Name = "from-${each.key}" }
}
resource "aws_ec2_transit_gateway_route_table_association" "ingress" {
  for_each                       = local.attachments
  transit_gateway_attachment_id  = each.value
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.ingress[each.key].id
}
resource "aws_ec2_transit_gateway_route" "private_space" {
  for_each                       = local.cidrs
  destination_cidr_block         = "10.0.0.0/8"
  blackhole                      = true
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.ingress[each.key].id
}
resource "aws_ec2_transit_gateway_route" "egress" {
  for_each                       = toset(["prod", "stage"])
  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = module.hub.attachment
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.ingress[each.key].id
}
resource "aws_ec2_transit_gateway_route" "to_hub" {
  for_each                       = var.omit_prod_return_route ? toset(["stage"]) : toset(["prod", "stage"])
  destination_cidr_block         = local.cidrs.hub
  transit_gateway_attachment_id  = module.hub.attachment
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.ingress[each.key].id
}
resource "aws_ec2_transit_gateway_route" "from_hub" {
  for_each                       = toset(["prod", "stage"])
  destination_cidr_block         = local.cidrs[each.key]
  transit_gateway_attachment_id  = local.attachments[each.key]
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.ingress["hub"].id
}
resource "aws_route" "hub_private_return" {
  for_each               = toset(["prod", "stage"])
  route_table_id         = module.hub.private_table
  destination_cidr_block = local.cidrs[each.key]
  transit_gateway_id     = aws_ec2_transit_gateway.hub.id
  depends_on             = [module.hub]
}
resource "aws_route" "nat_return" {
  for_each               = toset(["prod", "stage"])
  route_table_id         = module.hub.public_table
  destination_cidr_block = local.cidrs[each.key]
  transit_gateway_id     = aws_ec2_transit_gateway.hub.id
  depends_on             = [module.hub]
}
