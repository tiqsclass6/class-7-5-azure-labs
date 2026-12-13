# Takes over the login extension, group, and membership of a lab that was built by hand.
# Active only when import_existing is true. After the first apply these blocks do nothing.
# The user is looked up and never imported, so create_user must be false.
locals {
  import_group = var.import_existing && var.gate >= 6
}

data "azuread_group" "existing" {
  count = local.import_group ? 1 : 0

  display_name     = var.group_name
  security_enabled = true
}

import {
  for_each = var.import_existing ? toset(["existing"]) : toset([])
  to       = azurerm_arc_machine_extension.entra_login
  id       = "${data.azurerm_arc_machine.server.id}/extensions/AADLoginForWindows"
}

import {
  for_each = local.import_group ? toset(["existing"]) : toset([])
  to       = azuread_group.arc_users[0]
  id       = "/groups/${data.azuread_group.existing[0].object_id}"
}

import {
  for_each = local.import_group && var.user_in_group ? toset(["existing"]) : toset([])
  to       = azuread_group_member.lab_user[0]
  id       = "${data.azuread_group.existing[0].object_id}/member/${local.user_object_id}"
}
