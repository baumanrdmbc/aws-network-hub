mock_provider "aws" {
  mock_data "aws_availability_zones" { defaults = { zone_ids = ["use2-az1", "use2-az2"] } }
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111" } }
  mock_data "aws_ssm_parameter" { defaults = { value = "ami-0123456789abcdef0" } }
}
mock_provider "aws" {
  alias = "prod"
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111" } }
}
mock_provider "aws" {
  alias = "stage"
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111" } }
}
run "single_account" {
  command = plan
  assert {
    condition     = length(aws_ram_resource_share.network) == 0 && length(aws_ec2_transit_gateway_route_table_association.ingress) == 3
    error_message = "Every VPC needs a routing domain; local mode requires no RAM share."
  }
  assert {
    condition     = alltrue([for r in aws_ec2_transit_gateway_route.private_space : r.blackhole && r.destination_cidr_block == "10.0.0.0/8"]) && length(aws_ec2_transit_gateway_route.private_space) == 3
    error_message = "All three ingress tables must discard unlisted lab CIDRs."
  }
  assert {
    condition     = toset(keys(aws_ec2_transit_gateway_route.to_hub)) == toset(["prod", "stage"]) && toset(keys(aws_ec2_transit_gateway_route.from_hub)) == toset(["prod", "stage"]) && toset(keys(aws_route.nat_return)) == toset(["prod", "stage"])
    error_message = "The shared service and NAT need explicit forward and return paths."
  }
}
run "missing_return" {
  command = plan
  variables { omit_prod_return_route = true }
  assert {
    condition     = toset(keys(aws_ec2_transit_gateway_route.to_hub)) == toset(["stage"]) && length(aws_ec2_transit_gateway_route.egress) == 2
    error_message = "The exercise must preserve staging and each spoke's HTTPS egress."
  }
}
run "cross_account" {
  command = plan
  variables { multi_account = true }
  override_data {
    target = data.aws_caller_identity.prod
    values = { account_id = "222222222222" }
  }
  override_data {
    target = data.aws_caller_identity.stage
    values = { account_id = "333333333333" }
  }
  assert {
    condition     = length(aws_ram_resource_share.network) == 1 && toset(keys(aws_ram_principal_association.spokes)) == toset(["prod", "stage"])
    error_message = "Cross-account mode must share only with the two spokes."
  }
}
run "reject_mixed_identity" {
  command = plan
  variables { multi_account = true }
  expect_failures = [aws_ec2_transit_gateway.hub]
}
