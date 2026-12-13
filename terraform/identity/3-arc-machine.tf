# Gate 2 result. The Arc machine is created from inside the VM, so Terraform only reads it.
data "azurerm_arc_machine" "server" {
  name                = var.arc_machine_name
  resource_group_name = var.resource_group_name
}

# A warning, not an error, so access can still be revoked while the server is offline.
check "arc_connected" {
  assert {
    condition     = data.azurerm_arc_machine.server.status == "Connected"
    error_message = "The Arc machine is not Connected. Start the VM and wait a few minutes before installing the login extension."
  }
}
