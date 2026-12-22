# AI agents (MCP clients such as Claude Code) and what each may do.
#
# An agent never gets a Google Cloud credential. It gets a bearer token for the MCP
# server, with one role:
#   viewer    read scan status and reports
#   operator  viewer, plus start and stop scans (only inside allowed_target_cidrs)
# The MCP server then acts with its own service account (iam.tf).
#
# Secret Manager stores only SHA-256 hashes. The tokens are in the Terraform state, like
# the Entra user's password; `../scanctl mcp-connect NAME` uses one without printing it.
#
# Add or change an agent: edit mcp_agents and apply.
# Revoke: remove it from mcp_agents and apply (effective within about a minute).
# New token: terraform apply -replace='random_password.mcp_agent["NAME"]'

resource "random_password" "mcp_agent" {
  for_each = var.mcp_agents
  length   = 43 # letters and digits: about 256 bits
  special  = false
}

locals {
  # "ovm_" is the prefix the server expects (mcp_server/openvas_mcp/auth.py).
  mcp_agent_tokens = { for name, password in random_password.mcp_agent : name => "ovm_${password.result}" }
}

# With no agents this is an empty list, so removing the last agent revokes it too.
resource "google_secret_manager_secret_version" "mcp_tokens" {
  secret = google_secret_manager_secret.mcp_tokens.id
  secret_data = jsonencode({
    users = {
      for name, role in var.mcp_agents : name => {
        sha256  = sha256(local.mcp_agent_tokens[name])
        role    = role
        created = "terraform"
      }
    }
  })

  # Add the new list before destroying the old one, so the server always finds a version.
  lifecycle {
    create_before_destroy = true
  }
}
