# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssm_parameter
data "aws_ssm_parameter" "windows_2025" {
  name = "/aws/service/ami-windows-latest/Windows_Server-2025-English-Full-Base"
}

data "aws_ssm_parameter" "amazon_linux_2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# Gate 02: the bank's application server. Private, no public IP.
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance
resource "aws_instance" "app" {
  ami                         = data.aws_ssm_parameter.windows_2025.insecure_value
  instance_type               = "t3.medium"
  subnet_id                   = aws_subnet.lab["private1-a"].id
  vpc_security_group_ids      = [aws_security_group.web.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2.name
  associate_public_ip_address = false

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags        = merge(local.canonical_tags, { Name = "BALBANK-APP01" })
  volume_tags = merge(local.canonical_tags, { Name = "BALBANK-APP01" })

  # A newer AWS image must not replace a server that is already joined to the domain.
  lifecycle {
    ignore_changes = [ami]
  }

  # SSM needs outbound access and the role policies at first boot.
  depends_on = [
    aws_iam_role_policy_attachment.ec2,
    aws_route.private_nat,
    aws_route_table_association.lab,
    aws_vpc_security_group_egress_rule.all,
  ]
}

# Gate 08: control instance for the Gate 11 deny test. It is never joined to the domain.
resource "aws_instance" "control" {
  ami                         = data.aws_ssm_parameter.amazon_linux_2023.insecure_value
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.lab["private1-a"].id
  vpc_security_group_ids      = [aws_security_group.web.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2.name
  associate_public_ip_address = false

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags        = merge(local.control_tags, { Name = "NOT-BALERICA-TEST01" })
  volume_tags = merge(local.control_tags, { Name = "NOT-BALERICA-TEST01" })

  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_iam_role_policy_attachment.ec2]
}

# The control instance stays stopped. BALBANK-APP01 has no such rule, because Gate 10 stops and starts it.
resource "aws_ec2_instance_state" "control_stopped" {
  instance_id = aws_instance.control.id
  state       = "stopped"
}
