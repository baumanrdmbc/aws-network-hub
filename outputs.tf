output "lab" {
  description = "Runtime inputs for the read-only network probes and SSM Run Command checks."
  value = {
    region         = var.region
    profiles       = var.profiles
    probes         = { hub = module.hub.probe, prod = module.prod.probe, stage = module.stage.probe }
    transit_tables = { for k, v in aws_ec2_transit_gateway_route_table.ingress : k => v.id }
    fault_enabled  = var.omit_prod_return_route
  }
}
