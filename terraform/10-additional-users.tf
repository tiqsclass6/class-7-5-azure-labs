# Up to five more users with the same access as the first one: AWS (BalericaBank-Operator) and
# Google Cloud (the project role), with MFA. Access comes from the group, so nothing changes
# in either cloud: SCIM copies the users to AWS, and Google Cloud reads the group from the token.
# terraform apply asks for the five usernames (new_user_1 to new_user_5 in 2-variables.tf).
# An empty name means no user, so setting all five to "" removes the added users.

# One first password per user, kept in state only. Each user must change it at first sign-in.
# https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password
resource "random_password" "additional" {
  for_each = local.new_users

  length           = 24
  special          = true
  override_special = "!@#$%^*-_=+?"
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2
}

# https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/user
resource "azuread_user" "additional" {
  for_each = local.new_users

  user_principal_name   = each.value.upn
  display_name          = each.value.display_name
  given_name            = each.value.given_name # AWS needs both names, or SCIM fails
  surname               = each.value.surname
  mail                  = each.value.upn # the AWS app's SAML claims and SCIM email read user.mail
  mail_nickname         = each.key
  password              = random_password.additional[each.key].result
  force_password_change = true
  account_enabled       = true

  lifecycle {
    ignore_changes = [password, force_password_change]

    precondition {
      condition     = length(toset(local.new_usernames)) == length(local.new_usernames) && !contains(local.new_usernames, split("@", var.user_upn)[0])
      error_message = "The usernames must differ from each other and from ${var.user_upn}."
    }

    precondition {
      condition     = alltrue([for name in local.revoked_new_users : contains(local.new_usernames, name)])
      error_message = "Every name in revoked_new_users must be one of the added usernames."
    }
  }
}

# The users join the group in 4-entra-user.tf. The group is already assigned to the AWS app,
# so SCIM copies them on its next cycle (up to 40 minutes). This asks Entra to do it now:
# one provision-on-demand request for the group and its added members (the API takes up to five).
# It runs again whenever the added members change. It changes no setting on the AWS app.
# https://learn.microsoft.com/en-us/graph/api/synchronization-synchronizationjob-provisionondemand
resource "terraform_data" "aws_scim_sync" {
  # Counted by name, not object ID, so plan and import can evaluate it before apply.
  count = var.scim_provision_on_demand && length(local.active_new_usernames) > 0 ? 1 : 0

  triggers_replace = {
    group   = azuread_group.cross_cloud.object_id
    members = join(",", sort(local.new_user_members))
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    environment = {
      SP_ID      = data.azuread_service_principal.aws.object_id
      GROUP_ID   = azuread_group.cross_cloud.object_id
      MEMBER_IDS = join(" ", sort(local.new_user_members))
    }
    command = <<-EOT
      set -euo pipefail
      graph="https://graph.microsoft.com/v1.0/servicePrincipals/$SP_ID/synchronization/jobs"
      echo "SCIM: waiting 30 seconds for Entra to finish saving the users and the group..."
      sleep 30
      job=$(az rest --method get --url "$graph" --query "value[0].id" -o tsv)
      rule=$(az rest --method get --url "$graph/$job/schema" --query "synchronizationRules[0].id" -o tsv)
      members=$(printf '{"objectId":"%s","objectTypeName":"User"},' $MEMBER_IDS)
      body="{\"parameters\":[{\"ruleId\":\"$rule\",\"subjects\":[{\"objectId\":\"$GROUP_ID\",\"objectTypeName\":\"Group\",\"links\":{\"members\":[$${members%,}]}}]}]}"
      az rest --method post --url "$graph/$job/provisionOnDemand" --body "$body" -o none
      echo "SCIM: provision on demand requested for the group and $(echo $MEMBER_IDS | wc -w) added users. Check the result in the AWS app's Provisioning logs."
    EOT
  }

  depends_on = [azuread_app_role_assignment.aws]
}
