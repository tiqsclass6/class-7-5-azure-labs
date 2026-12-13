# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet
resource "aws_subnet" "lab" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.lab.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.zone
  map_public_ip_on_launch = each.value.tier == "public"

  tags = merge(
    contains(local.tagged_subnets, each.key) ? local.canonical_tags : {},
    { Name = "${var.project}-${each.key}" }
  )
}

# One route table per tier.
resource "aws_route_table" "lab" {
  for_each = local.tiers

  vpc_id = aws_vpc.lab.id

  tags = { Name = "${var.project}-${each.key}-rt" }
}

resource "aws_route_table_association" "lab" {
  for_each = local.subnets

  subnet_id      = aws_subnet.lab[each.key].id
  route_table_id = aws_route_table.lab[each.value.tier].id
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.lab["public"].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.lab.id
}
