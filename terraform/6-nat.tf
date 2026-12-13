# Regional NAT gateway: one gateway for the VPC, not tied to a subnet. AWS manages its Elastic IPs.
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/nat_gateway
resource "aws_nat_gateway" "lab" {
  vpc_id            = aws_vpc.lab.id
  availability_mode = "regional"

  tags = { Name = "${var.project}-nat-regional" }

  depends_on = [aws_internet_gateway.lab]
}

resource "aws_route" "private_nat" {
  for_each = toset(["private1", "private2"])

  route_table_id         = aws_route_table.lab[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.lab.id
}
