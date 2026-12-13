# Gate 6.
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/group
resource "azuread_group" "arc_users" {
  count = var.gate >= 6 ? 1 : 0

  display_name            = var.group_name
  mail_nickname           = replace(var.group_name, "_", "")
  description             = "Users authorized for standard login to SEIR Azure Arc servers"
  security_enabled        = true
  prevent_duplicate_names = true

  lifecycle {
    ignore_changes = [members, owners]
  }
}

# Gate 7 keeps the membership and removes only the role.
resource "azuread_group_member" "lab_user" {
  count = var.gate >= 6 && var.user_in_group ? 1 : 0

  group_object_id  = azuread_group.arc_users[0].object_id
  member_object_id = local.user_object_id
}
