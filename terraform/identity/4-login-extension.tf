# Gate 3. Joins the server to Entra ID and allows Entra sign-in. An empty mdmId means no Intune enrollment.
# https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/arc_machine_extension
resource "azurerm_arc_machine_extension" "entra_login" {
  name                      = "AADLoginForWindows"
  arc_machine_id            = data.azurerm_arc_machine.server.id
  location                  = data.azurerm_arc_machine.server.location
  publisher                 = "Microsoft.Azure.ActiveDirectory"
  type                      = "AADLoginForWindows"
  automatic_upgrade_enabled = true
  settings                  = jsonencode({ mdmId = "" })
}
