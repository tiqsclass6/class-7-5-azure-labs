# Workload identity for BALBANK-APP01. This is separate from the human access in terraform/identity/.
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role
resource "aws_iam_role" "ec2" {
  name               = var.ec2_role_name
  assume_role_policy = file("${path.module}/../policies/trust.json")
}

resource "aws_iam_role_policy_attachment" "ec2" {
  for_each = toset([
    "AmazonSSMManagedInstanceCore",
    "AmazonSSMDirectoryServiceAccess",
  ])

  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}

resource "aws_iam_instance_profile" "ec2" {
  name = var.ec2_role_name
  role = aws_iam_role.ec2.name
}
