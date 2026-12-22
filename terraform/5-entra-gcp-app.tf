# The app that Google Cloud trusts. It uses the OIDC implicit flow (ID tokens only),
# so there is no client secret to store.
# https://docs.cloud.google.com/iam/docs/workforce-sign-in-microsoft-entra-id
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application

# Sign-in permissions the app needs from Microsoft Graph, looked up by name.
locals {
  gcp_signin_scopes = ["openid", "profile", "email"]
}

data "azuread_service_principal" "msgraph" {
  client_id = "00000003-0000-0000-c000-000000000000" # Microsoft Graph (same in every tenant)
}

resource "azuread_application" "gcp" {
  display_name     = var.gcp_app_name
  sign_in_audience = "AzureADMyOrg"

  # Put only the groups assigned to this app in the token, so a user in many groups
  # does not go over the token's group limit.
  group_membership_claims = ["ApplicationGroup"]

  web {
    redirect_uris = [local.gcp_redirect_uri]

    implicit_grant {
      id_token_issuance_enabled = true
    }
  }

  optional_claims {
    id_token {
      name = "groups"
    }
  }

  required_resource_access {
    resource_app_id = data.azuread_service_principal.msgraph.client_id

    dynamic "resource_access" {
      for_each = local.gcp_signin_scopes
      content {
        id   = data.azuread_service_principal.msgraph.oauth2_permission_scope_ids[resource_access.value]
        type = "Scope"
      }
    }
  }
}

# Only assigned users and groups can sign in to the app.
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal
resource "azuread_service_principal" "gcp" {
  client_id                    = azuread_application.gcp.client_id
  app_role_assignment_required = true
}

# Admin consent for the sign-in permissions, for the whole tenant. Without it, the
# tenant's user consent setting stops users with "Need admin approval".
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal_delegated_permission_grant
resource "azuread_service_principal_delegated_permission_grant" "gcp_signin" {
  service_principal_object_id          = azuread_service_principal.gcp.object_id
  resource_service_principal_object_id = data.azuread_service_principal.msgraph.object_id
  claim_values                         = local.gcp_signin_scopes
}

# The app has no roles of its own, so the group gets the default access role (all zeros).
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/app_role_assignment
resource "azuread_app_role_assignment" "gcp" {
  app_role_id         = "00000000-0000-0000-0000-000000000000"
  principal_object_id = azuread_group.cross_cloud.object_id
  resource_object_id  = azuread_service_principal.gcp.object_id
}
