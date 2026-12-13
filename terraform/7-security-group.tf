# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group
resource "aws_security_group" "web" {
  name        = "${var.project}-web-sg"
  description = "Restricted SSH, HTTP, and mybank access"
  vpc_id      = aws_vpc.lab.id

  tags = merge(local.canonical_tags, { Name = "${var.project}-web-sg" })
}

# Terraform removes the allow-all outbound rule AWS adds by default. SSM and the domain join need it.
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.web.id
  description       = "Outbound for SSM, updates, and the directory"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "allowed" {
  for_each = var.allowed_cidr == "" ? {} : { "22-SSH" = 22, "80-HTTP" = 80, "8000-mybank" = 8000 }

  security_group_id = aws_security_group.web.id
  description       = each.key
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = var.allowed_cidr
}
