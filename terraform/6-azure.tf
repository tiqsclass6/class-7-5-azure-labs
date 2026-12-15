# Gate 2. Holds the Arc machine, which azcmagent creates from inside the VM.
# The provider refuses to delete this group while the Arc machine is still in it.

# https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group
resource "azurerm_resource_group" "arc" {
  name     = var.resource_group_name
  location = var.location
}
