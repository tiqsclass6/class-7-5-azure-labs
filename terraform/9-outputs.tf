output "user_upn" {
  description = "Sign-in name of the new Entra user."
  value       = azuread_user.cross_cloud.user_principal_name
}

output "initial_password" {
  description = "First password. The user must change it at first sign-in. Show it with: terraform output -raw initial_password"
  value       = random_password.user.result
  sensitive   = true
}

output "new_user_upns" {
  description = "Sign-in names of the five added users."
  value       = { for name, user in azuread_user.additional : name => user.user_principal_name }
}

output "new_user_initial_passwords" {
  description = "First passwords of the added users. Each must change it at first sign-in. Show one with: terraform output -json new_user_initial_passwords | jq -r '.\"first.last\"'"
  value       = { for name, password in random_password.additional : name => password.result }
  sensitive   = true
}

output "group_object_id" {
  description = "Object ID of the Entra group that carries the access."
  value       = azuread_group.cross_cloud.object_id
}

output "entra_my_apps_url" {
  description = "Where the user signs in. Both clouds appear as tiles after sign-in."
  value       = "https://myapps.microsoft.com"
}

output "gcp_console_sign_in_url" {
  description = "Google Cloud console sign-in through Entra."
  value       = local.gcp_console_sign_in_url
}

output "aws_access" {
  description = "Whether the AWS permission set is assigned yet."
  value = var.aws_group_synced ? "Assigned: ${var.group_name} has ${var.aws_permission_set_name} on the AWS account." : (
    "Not yet. Wait for SCIM to copy ${var.group_name} to AWS (up to 40 minutes, or use Provision on demand in Entra), then set aws_group_synced = true and apply again."
  )
}

# Start AWS sign-in here (SP-initiated). The My Apps tile starts an IdP-initiated sign-in,
# which the shared AWS app currently answers with a persistent Name ID that AWS rejects.
output "aws_access_portal_url" {
  description = "AWS access portal for this IAM Identity Center instance."
  value       = var.aws_group_synced ? "https://${tolist(data.aws_ssoadmin_instances.this[0].identity_store_ids)[0]}.awsapps.com/start" : "Available after stage 2."
}

output "ai_agent_client_id" {
  description = "Client ID the AI audit agent signs in with."
  value       = azuread_application.ai_agent.client_id
}

output "ai_agent_client_secret" {
  description = "The AI audit agent's client secret. Do not print it; docs/RUNBOOK.md section 14 passes it straight to the sign-in."
  value       = azuread_application_password.ai_agent.value
  sensitive   = true
}

output "next_steps" {
  description = "What to do after apply."
  value       = <<-EOT
    1. Give the user their sign-in name and the password from: terraform output -raw initial_password
    2. The user signs in at https://myapps.microsoft.com in a private window, sets a new password, and registers MFA.
    3. Google Cloud: open the gcp_console_sign_in_url output.
    4. AWS: after stage 2, open the aws_access_portal_url output (not the My Apps tile; see docs/RUNBOOK.md section 6.2).
    5. Added users: give each their name from new_user_upns and their first password (terraform output -json new_user_initial_passwords). They sign in the same way; see docs/RUNBOOK.md section 11.
  EOT
}
