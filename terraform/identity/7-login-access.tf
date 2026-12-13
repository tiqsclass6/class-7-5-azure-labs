# Who may sign in to the server over RDP:
#   gates 3 and 4: nobody   gate 5: the user   gate 6: the group   gate 7: nobody
# https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment
locals {
  login_role = "Virtual Machine User Login"
}

# Gate 5.
resource "azurerm_role_assignment" "user_login" {
  count = var.gate == 5 ? 1 : 0

  scope                = data.azurerm_arc_machine.server.id
  role_definition_name = local.login_role
  principal_id         = local.user_object_id
  principal_type       = "User"
}

# Gate 6.
resource "azurerm_role_assignment" "group_login" {
  count = var.gate == 6 ? 1 : 0

  scope                = data.azurerm_arc_machine.server.id
  role_definition_name = local.login_role
  principal_id         = azuread_group.arc_users[0].object_id
  principal_type       = "Group"
}
