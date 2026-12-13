# Gate 09. https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set
data "aws_ssoadmin_instances" "this" {
  count = var.create_operator_access ? 1 : 0
}

# SCIM creates this group in AWS. Terraform only reads it.
data "aws_identitystore_group" "operators" {
  count = var.create_operator_access ? 1 : 0

  identity_store_id = tolist(data.aws_ssoadmin_instances.this[0].identity_store_ids)[0]

  alternate_identifier {
    unique_attribute {
      attribute_path  = "DisplayName"
      attribute_value = local.operator_group
    }
  }
}

resource "aws_ssoadmin_permission_set" "operator" {
  count = var.create_operator_access ? 1 : 0

  name             = "BalericaBank-Operator"
  description      = "Operational access to tagged Balerica Bank SEIR resources"
  instance_arn     = tolist(data.aws_ssoadmin_instances.this[0].arns)[0]
  session_duration = "PT1H"
}

# The policy file is the single source. Its account ID placeholder is filled in here.
resource "aws_ssoadmin_permission_set_inline_policy" "operator" {
  count = var.create_operator_access ? 1 : 0

  instance_arn       = aws_ssoadmin_permission_set.operator[0].instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.operator[0].arn

  inline_policy = replace(
    file("${path.module}/../../policies/balerica_operator_policy.json"),
    "ec2:us-east-1:<AWS_ACCOUNT_ID>:",
    "ec2:${var.region}:${var.expected_account_id}:"
  )
}

resource "aws_ssoadmin_account_assignment" "operators" {
  count = var.create_operator_access ? 1 : 0

  instance_arn       = aws_ssoadmin_permission_set.operator[0].instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.operator[0].arn
  principal_id       = data.aws_identitystore_group.operators[0].group_id
  principal_type     = "GROUP"
  target_id          = var.expected_account_id
  target_type        = "AWS_ACCOUNT"

  depends_on = [aws_ssoadmin_permission_set_inline_policy.operator]
}
