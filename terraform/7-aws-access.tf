# AWS reuses the connection built in cross-cloud-iam-azure-to-aws-lab: the Entra gallery app
# (SAML for sign-in, SCIM for provisioning) and the BalericaBank-Operator permission set.
# Terraform only reads them; it does not change them or that lab's groups.

data "azuread_service_principal" "aws" {
  display_name = var.aws_app_name
}

# Stage 1. Assigning the group to the app puts it in SCIM scope, so the next sync copies
# the group and the user to AWS. The assignment uses the app's "User" role, as the portal does.
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/app_role_assignment
resource "azuread_app_role_assignment" "aws" {
  app_role_id         = one([for role in data.azuread_service_principal.aws.app_roles : role.id if role.display_name == "User"])
  principal_object_id = azuread_group.cross_cloud.object_id
  resource_object_id  = data.azuread_service_principal.aws.object_id
}

# Stage 2 (aws_group_synced = true). SCIM has created the group in AWS; give it the permission set.
data "aws_ssoadmin_instances" "this" {
  count = var.aws_group_synced ? 1 : 0
}

# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssoadmin_permission_set
data "aws_ssoadmin_permission_set" "operator" {
  count = var.aws_group_synced ? 1 : 0

  instance_arn = tolist(data.aws_ssoadmin_instances.this[0].arns)[0]
  name         = var.aws_permission_set_name
}

# SCIM creates this group in AWS. Terraform only reads it. Listing the groups (instead of
# looking up one by name) lets the assignment below stop with a clear message when the
# group is not there yet.
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/identitystore_groups
data "aws_identitystore_groups" "all" {
  count = var.aws_group_synced ? 1 : 0

  identity_store_id = tolist(data.aws_ssoadmin_instances.this[0].identity_store_ids)[0]
}

locals {
  aws_group_id = var.aws_group_synced ? one([
    for group in data.aws_identitystore_groups.all[0].groups : group.group_id if group.display_name == var.group_name
  ]) : null
}

# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_account_assignment
resource "aws_ssoadmin_account_assignment" "cross_cloud" {
  count = var.aws_group_synced ? 1 : 0

  instance_arn       = tolist(data.aws_ssoadmin_instances.this[0].arns)[0]
  permission_set_arn = data.aws_ssoadmin_permission_set.operator[0].arn
  principal_id       = local.aws_group_id
  principal_type     = "GROUP"
  target_id          = var.aws_account_id
  target_type        = "AWS_ACCOUNT"

  lifecycle {
    precondition {
      condition     = local.aws_group_id != null
      error_message = "The group ${var.group_name} is not in AWS IAM Identity Center yet. Stage 2 runs after stage 1 and the SCIM sync: set aws_group_synced = false and apply (stage 1), wait for SCIM or use Provision on demand in Entra, then set aws_group_synced = true and apply again. See docs/RUNBOOK.md sections 3 to 5.2."
    }
  }
}
