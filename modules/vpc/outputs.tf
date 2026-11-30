output "attachment" { value = aws_ec2_transit_gateway_vpc_attachment.this.id }
output "private_table" { value = aws_route_table.private.id }
output "public_table" { value = one(aws_route_table.public[*].id) }
output "probe" {
  value = { id = aws_instance.probe.id, ip = aws_instance.probe.private_ip }
}
