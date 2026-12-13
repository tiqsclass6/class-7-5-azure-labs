locals {
  user_count     = var.gate >= 4 && var.create_user ? 1 : 0
  user_object_id = var.gate < 4 ? null : var.create_user ? azuread_user.lab[0].object_id : data.azuread_user.existing[0].object_id
}

# A throwaway value, because Terraform keeps it in state.
# Reset the password in the Entra admin center before the first sign-in.
resource "random_password" "user" {
  count = local.user_count

  length      = 32
  min_lower   = 2
  min_upper   = 2
  min_numeric = 2
  min_special = 2
}

# Gate 4. Creating the user grants no access to the server.
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/user
resource "azuread_user" "lab" {
  count = local.user_count

  user_principal_name   = var.user_upn
  display_name          = var.user_display_name
  mail_nickname         = split("@", var.user_upn)[0]
  password              = random_password.user[0].result
  force_password_change = true

  lifecycle {
    # Terraform must not undo a password reset or re-enable an account that was disabled on purpose.
    ignore_changes = [password, force_password_change, account_enabled]
  }
}

data "azuread_user" "existing" {
  count = var.gate >= 4 && !var.create_user ? 1 : 0

  user_principal_name = var.user_upn
}
