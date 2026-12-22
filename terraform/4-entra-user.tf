# The first password. The user must change it at first sign-in, when Entra also asks them
# to register MFA. Terraform keeps this value in state only; see it with
# terraform output -raw initial_password
# https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password
resource "random_password" "user" {
  length           = 24
  special          = true
  override_special = "!@#$%^*-_=+?"
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2
}

# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/user
resource "azuread_user" "cross_cloud" {
  user_principal_name   = var.user_upn
  display_name          = var.user_display_name
  given_name            = var.user_given_name # AWS needs both names, or SCIM fails
  surname               = var.user_surname
  mail                  = var.user_upn # the AWS app's SAML claims and SCIM email read user.mail
  mail_nickname         = split("@", var.user_upn)[0]
  password              = random_password.user.result
  force_password_change = true
  account_enabled       = true

  # After the user sets their own password, a later apply must not put the first one back.
  lifecycle {
    ignore_changes = [password, force_password_change]
  }
}

# This group carries all access: the AWS app, the Google Cloud app, and the roles in both clouds.
# Setting user_in_group = false removes the first user's access everywhere; revoked_new_users
# does the same for the added users (10-additional-users.tf).
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/group
resource "azuread_group" "cross_cloud" {
  display_name            = var.group_name
  mail_nickname           = var.group_name
  description             = "Cross-cloud access to AWS and Google Cloud through Microsoft Entra ID"
  security_enabled        = true
  prevent_duplicate_names = true

  members = concat(var.user_in_group ? [azuread_user.cross_cloud.object_id] : [], local.new_user_members)
}
