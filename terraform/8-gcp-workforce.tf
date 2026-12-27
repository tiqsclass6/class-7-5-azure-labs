# Google Cloud trusts Entra through Workforce Identity Federation. Users need no Google account.
# Needs the Workforce Identity Pool Admin role (roles/iam.workforcePoolAdmin) on the organization.
# https://docs.cloud.google.com/iam/docs/workforce-sign-in-microsoft-entra-id
# https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/iam_workforce_pool
resource "google_iam_workforce_pool" "entra" {
  workforce_pool_id = var.workforce_pool_id
  parent            = "organizations/${var.gcp_organization_id}"
  location          = "global"
  display_name      = "Entra ID cross-cloud users"
  description       = "Microsoft Entra ID users signing in to Google Cloud"
  session_duration  = "3600s"
}

# Google's recommended Entra mapping: the immutable object ID (oid) is the user's identity,
# and group object IDs come from the groups claim.
# https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/iam_workforce_pool_provider
resource "google_iam_workforce_pool_provider" "entra" {
  workforce_pool_id = google_iam_workforce_pool.entra.workforce_pool_id
  location          = google_iam_workforce_pool.entra.location
  provider_id       = var.workforce_provider_id
  display_name      = "Microsoft Entra ID"
  description       = "OIDC sign-in through the Entra app ${var.gcp_app_name}"

  # google.posix_username is the Linux username for the server login test (12-vm-login-test.tf).
  # It ends with the first 8 characters of the user's object ID. Google keeps a deleted user's Linux
  # username reserved, so a rebuilt user (new object ID) needs a new one. Limit: 32 characters.
  attribute_mapping = merge(
    {
      "google.subject"      = "assertion.oid"
      "google.groups"       = "assertion.groups"
      "google.display_name" = "assertion.preferred_username"
    },
    var.vm_login_test ? { "google.posix_username" = "assertion.preferred_username.split('@')[0] + '_' + assertion.oid.split('-')[0]" } : {}
  )

  # Accept tokens from this tenant only.
  attribute_condition = "assertion.tid == '${var.tenant_id}'"

  oidc {
    issuer_uri = local.entra_issuer
    client_id  = azuread_application.gcp.client_id

    web_sso_config {
      response_type             = "ID_TOKEN"
      assertion_claims_behavior = "ONLY_ID_TOKEN_CLAIMS"
    }
  }
}

# Members of the Entra group get the role on the project.
# https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/google_project_iam
resource "google_project_iam_member" "cross_cloud" {
  project = var.gcp_project_id
  role    = var.gcp_role
  member  = local.gcp_group_principal

  depends_on = [google_iam_workforce_pool_provider.entra]
}
