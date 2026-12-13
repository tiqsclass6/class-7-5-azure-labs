output "gate" {
  description = "Gate this build is at."
  value       = var.gate

  # Any other workspace has its own empty state, so Terraform would try to build the lab again.
  precondition {
    condition     = terraform.workspace == "identity"
    error_message = "Wrong workspace. Run: terraform workspace select identity"
  }
}

output "login_access" {
  description = "Who holds the login role on the server."
  value = (
    var.gate == 5 ? "${var.user_upn}, assigned directly" :
    var.gate == 6 && var.user_in_group ? "Members of ${var.group_name}, including ${var.user_upn}" :
    var.gate == 6 ? "Members of ${var.group_name}. ${var.user_upn} is not a member" :
    "Nobody"
  )
}

output "identities" {
  description = "Object IDs for the gate documents."

  value = {
    arc_machine_identity = one(data.azurerm_arc_machine.server.identity[*].principal_id)
    user                 = local.user_object_id
    group                = one(azuread_group.arc_users[*].object_id)
  }
}
