# MFA for the user on every Entra sign-in, including AWS and Google Cloud. Needs Entra ID P1 or P2.
# The policy covers only this project's users (the first user and the five added users),
# so it cannot lock out an administrator.
# Terraform cannot register an MFA method for the user: Entra asks them to register one
# at their first sign-in.
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/conditional_access_policy
resource "azuread_conditional_access_policy" "mfa" {
  display_name = "Require MFA for cross-cloud users"
  state        = var.mfa_policy_state

  conditions {
    client_app_types = ["all"]

    applications {
      included_applications = ["All"]
    }

    users {
      included_users = concat([azuread_user.cross_cloud.object_id], [for user in azuread_user.additional : user.object_id])
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["mfa"]
  }
}
