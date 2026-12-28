# An identity for an AI agent (Claude Code) that audits this lab: an app registration and
# service principal that can read the Entra objects and change nothing.
#
# Each permission is one the audit needs, and all of them are read-only:
#   User.Read.All                  the lab users
#   GroupMember.Read.All           the group and its members (not group conversations)
#   Application.Read.All           the AWS and Google Cloud apps and their assignments
#   Policy.Read.All                the MFA policy (Graph refuses the narrower
#                                  Policy.Read.ConditionalAccess for this call)
#   AuditLog.Read.All              sign-ins with MFA
# Microsoft Graph has no per-object scope for these, so they read the whole tenant.
#
# Stop the agent: ai_agent_enabled = false, then apply. Entra then refuses its sign-ins.
locals {
  ai_agent_graph_roles = ["User.Read.All", "GroupMember.Read.All", "Application.Read.All", "Policy.Read.All", "AuditLog.Read.All"]
}

# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application
resource "azuread_application" "ai_agent" {
  display_name     = var.ai_agent_app_name
  sign_in_audience = "AzureADMyOrg"

  required_resource_access {
    resource_app_id = data.azuread_service_principal.msgraph.client_id

    dynamic "resource_access" {
      for_each = local.ai_agent_graph_roles
      content {
        id   = data.azuread_service_principal.msgraph.app_role_ids[resource_access.value]
        type = "Role"
      }
    }
  }

  lifecycle {
    precondition {
      condition     = alltrue([for role in local.ai_agent_graph_roles : can(regex("\\.Read(Basic)?\\.", role))])
      error_message = "The AI agent is read-only: every entry in ai_agent_graph_roles must be a Read permission."
    }
  }
}

# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal
resource "azuread_service_principal" "ai_agent" {
  client_id       = azuread_application.ai_agent.client_id
  account_enabled = var.ai_agent_enabled
}

# Admin consent, one assignment per permission.
# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/app_role_assignment
resource "azuread_app_role_assignment" "ai_agent_graph" {
  for_each            = toset(local.ai_agent_graph_roles)
  app_role_id         = data.azuread_service_principal.msgraph.app_role_ids[each.value]
  principal_object_id = azuread_service_principal.ai_agent.object_id
  resource_object_id  = data.azuread_service_principal.msgraph.object_id
}

# The agent's only credential: a client secret that expires. The first apply after the
# expiry makes a new one. Like the user's password, it exists only in the state.
resource "time_rotating" "ai_agent_secret" {
  rotation_days = var.ai_agent_secret_days
}

# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application_password
resource "azuread_application_password" "ai_agent" {
  application_id = azuread_application.ai_agent.id
  display_name   = "terraform"
  end_date       = time_rotating.ai_agent_secret.rotation_rfc3339

  # Destroy removes the secret before the service principal. Deleting both at once made
  # Entra answer the secret's removal with a 404 (docs/RUNBOOK.md section 15.2).
  depends_on = [azuread_service_principal.ai_agent]
}
