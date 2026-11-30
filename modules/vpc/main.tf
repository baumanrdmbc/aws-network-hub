resource "aws_vpc" "lab" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "lab-${var.name}" }
}
locals {
  zones        = { for i, az in var.az_ids : tostring(i) => az }
  public_zones = var.is_hub ? local.zones : {}
}
resource "aws_subnet" "private" {
  for_each             = local.zones
  vpc_id               = aws_vpc.lab.id
  availability_zone_id = each.value
  cidr_block           = cidrsubnet(var.cidr, 8, tonumber(each.key))
  tags                 = { Name = "${var.name}-private-${each.value}" }
}
resource "aws_subnet" "public" {
  for_each             = local.public_zones
  vpc_id               = aws_vpc.lab.id
  availability_zone_id = each.value
  cidr_block           = cidrsubnet(var.cidr, 8, 100 + tonumber(each.key))
  tags                 = { Name = "${var.name}-public-${each.value}" }
}
resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  transit_gateway_id                              = var.transit_gateway_id
  vpc_id                                          = aws_vpc.lab.id
  subnet_ids                                      = values(aws_subnet.private)[*].id
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false
  tags                                            = { Name = "lab-${var.name}" }
}
resource "aws_internet_gateway" "egress" {
  count  = var.is_hub ? 1 : 0
  vpc_id = aws_vpc.lab.id
}
resource "aws_eip" "nat" {
  count  = var.is_hub ? 1 : 0
  domain = "vpc"
}
resource "aws_nat_gateway" "egress" {
  count         = var.is_hub ? 1 : 0
  subnet_id     = aws_subnet.public["0"].id
  allocation_id = aws_eip.nat[0].id
  depends_on    = [aws_internet_gateway.egress]
}
resource "aws_route_table" "public" {
  count  = var.is_hub ? 1 : 0
  vpc_id = aws_vpc.lab.id
}
resource "aws_route" "internet" {
  count                  = var.is_hub ? 1 : 0
  route_table_id         = aws_route_table.public[0].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.egress[0].id
}
resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public[0].id
}
resource "aws_route_table" "private" { vpc_id = aws_vpc.lab.id }
resource "aws_route_table_association" "private" {
  for_each       = aws_subnet.private
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}
resource "aws_route" "nat" {
  count                  = var.is_hub ? 1 : 0
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.egress[0].id
}
resource "aws_route" "transit" {
  count                  = var.is_hub ? 0 : 1
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  transit_gateway_id     = var.transit_gateway_id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.this]
}
resource "aws_network_acl" "private" {
  vpc_id     = aws_vpc.lab.id
  subnet_ids = values(aws_subnet.private)[*].id
  tags       = { Name = "${var.name}-private" }
}
resource "aws_network_acl_rule" "ingress_https" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 100
  rule_action    = "allow"
  egress         = false
  protocol       = "tcp"
  cidr_block     = "0.0.0.0/0"
  from_port      = 443
  to_port        = 443
}
resource "aws_network_acl_rule" "ingress_return" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 110
  rule_action    = "allow"
  egress         = false
  protocol       = "tcp"
  cidr_block     = "0.0.0.0/0"
  from_port      = 1024
  to_port        = 65535
}
resource "aws_network_acl_rule" "ingress_ping" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 120
  rule_action    = "allow"
  egress         = false
  protocol       = "icmp"
  cidr_block     = "10.40.0.0/14"
  icmp_type      = -1
  icmp_code      = -1
}
resource "aws_network_acl_rule" "egress_https" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 100
  rule_action    = "allow"
  egress         = true
  protocol       = "tcp"
  cidr_block     = "0.0.0.0/0"
  from_port      = 443
  to_port        = 443
}
resource "aws_network_acl_rule" "egress_return" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 110
  rule_action    = "allow"
  egress         = true
  protocol       = "tcp"
  cidr_block     = "0.0.0.0/0"
  from_port      = 1024
  to_port        = 65535
}
resource "aws_network_acl_rule" "egress_ping" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 120
  rule_action    = "allow"
  egress         = true
  protocol       = "icmp"
  cidr_block     = "10.40.0.0/14"
  icmp_type      = -1
  icmp_code      = -1
}
