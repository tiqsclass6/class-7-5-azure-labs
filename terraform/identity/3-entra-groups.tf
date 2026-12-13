locals {
  access_groups  = toset(["AWS_Balerica_ReadOnly", "AWS_Balerica_Operators", "AWS_Balerica_Admins"])
  operator_group = "AWS_Balerica_Operators"
}

# Gate 07. Members are added by hand. If Terraform managed them, the next apply would restore
# the access that Gate 12 revokes.
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/group
resource "azuread_group" "access" {
  for_each = local.access_groups

  display_name            = each.key
  mail_nickname           = each.key
  description             = "Gate 07 Balerica workforce group (SEIR-1 lab)"
  security_enabled        = true
  prevent_duplicate_names = true

  lifecycle {
    ignore_changes = [members, owners]
  }
}

data "azuread_service_principal" "identity_center" {
  count = var.assign_groups_to_app ? 1 : 0

  display_name = var.entra_app_name
}

# The assignment uses the app's "User" role, as the portal does.
resource "azuread_app_role_assignment" "access" {
  for_each = var.assign_groups_to_app ? local.access_groups : toset([])

  app_role_id         = one([for role in data.azuread_service_principal.identity_center[0].app_roles : role.id if role.display_name == "User"])
  principal_object_id = azuread_group.access[each.key].object_id
  resource_object_id  = data.azuread_service_principal.identity_center[0].object_id
}
