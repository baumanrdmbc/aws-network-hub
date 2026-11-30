mock_provider "aws" {}

variables {
  name               = "test"
  cidr               = "10.41.0.0/16"
  az_ids             = ["use2-az1", "use2-az2"]
  ami                = "ami-0123456789abcdef0"
  transit_gateway_id = "tgw-0123456789abcdef0"
  is_hub             = false
}

run "private_spoke" {
  command = plan
  module { source = "./modules/vpc" }

  assert {
    condition     = length(aws_subnet.private) == 2 && length(aws_subnet.public) == 0 && length(aws_nat_gateway.egress) == 0 && length(aws_route.transit) == 1
    error_message = "Spokes require two private subnets, transit egress and no public infrastructure."
  }
  assert {
    condition     = !aws_instance.probe.associate_public_ip_address && alltrue([for rule in aws_security_group.probe.ingress : rule.protocol == "icmp" && rule.from_port == 8])
    error_message = "The probe must have a private address and accept only echo requests."
  }
}
run "central_egress" {
  command = plan
  module { source = "./modules/vpc" }
  variables { is_hub = true }
  assert {
    condition     = length(aws_nat_gateway.egress) == 1 && length(aws_route.nat) == 1 && length(aws_internet_gateway.egress) == 1 && length(aws_subnet.public) == 2
    error_message = "The hub owns the lab's single public NAT and internet gateway."
  }
}
