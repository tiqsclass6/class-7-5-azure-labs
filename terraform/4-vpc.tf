# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc
resource "aws_vpc" "lab" {
  cidr_block           = "${var.network_prefix}.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.canonical_tags, { Name = "${var.project}-vpc" })
}

# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/internet_gateway
resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id

  tags = { Name = "${var.project}-igw" }
}
