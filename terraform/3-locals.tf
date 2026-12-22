locals {
  # Google Cloud addresses for the workforce pool provider.
  workforce_provider_path = "locations/global/workforcePools/${var.workforce_pool_id}/providers/${var.workforce_provider_id}"
  gcp_redirect_uri        = "https://auth.cloud.google/signin-callback/${local.workforce_provider_path}"
  gcp_console_sign_in_url = "https://auth.cloud.google/signin/${local.workforce_provider_path}?continueUrl=${urlencode("https://console.cloud.google/home/dashboard?project=${var.gcp_project_id}")}"

  # Entra issues the ID tokens that Google Cloud checks.
  entra_issuer = "https://login.microsoftonline.com/${var.tenant_id}/v2.0"

  # Every member of the Entra group, as Google Cloud sees them. Groups are matched by object ID.
  gcp_group_principal = "principalSet://iam.googleapis.com/locations/global/workforcePools/${var.workforce_pool_id}/group/${azuread_group.cross_cloud.object_id}"

  # The added users (10-additional-users.tf), up to five; empty names are skipped. The usernames are first.last;
  # the first and last names come from them, because AWS SCIM needs both.
  user_domain   = split("@", var.user_upn)[1]
  new_usernames = [for name in [var.new_user_1, var.new_user_2, var.new_user_3, var.new_user_4, var.new_user_5] : lower(trimspace(name)) if trimspace(name) != ""]
  new_users = {
    for name in toset(local.new_usernames) : name => {
      upn          = "${name}@${local.user_domain}"
      given_name   = title(split(".", name)[0])
      surname      = title(split(".", name)[1])
      display_name = "${title(split(".", name)[0])} ${title(split(".", name)[1])}"
    }
  }
  revoked_new_users = [for name in var.revoked_new_users : lower(trimspace(name))]

  # Added users who are in the group (not revoked).
  new_user_members = [for name, user in azuread_user.additional : user.object_id if !contains(local.revoked_new_users, name)]
  # Same users by name: known at plan time (from variables), so it can drive count.
  active_new_usernames = [for name in keys(local.new_users) : name if !contains(local.revoked_new_users, name)]
}
