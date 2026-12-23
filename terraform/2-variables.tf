# ---------------------------------------------------------------------------
# Accounts. Real values go in terraform.tfvars, which Git ignores.
# ---------------------------------------------------------------------------

variable "tenant_id" {
  description = "Microsoft Entra tenant ID."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.tenant_id))
    error_message = "tenant_id must be a GUID."
  }
}

variable "aws_account_id" {
  description = "12-digit ID of the AWS account from the cross-cloud-iam-azure-to-aws-lab. The run stops if the AWS login is for another account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "aws_account_id must be exactly 12 digits."
  }
}

variable "aws_region" {
  description = "Region of the IAM Identity Center instance."
  type        = string
  default     = "us-east-1"
}

variable "aws_profile" {
  description = "AWS CLI profile with IAM Identity Center admin rights. Leave null to use the default credentials."
  type        = string
  default     = null
}

variable "gcp_organization_id" {
  description = "Numeric ID of the Google Cloud organization that owns the workforce pool."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.gcp_organization_id))
    error_message = "gcp_organization_id must be the numeric organization ID."
  }
}

variable "gcp_project_id" {
  description = "Google Cloud project the user gets access to. Also used as the quota project for workforce pool calls."
  type        = string
  default     = "class-6-5-tiqs"
}

# ---------------------------------------------------------------------------
# The user and the group
# ---------------------------------------------------------------------------

variable "user_upn" {
  description = "Sign-in name of the Entra user that Terraform creates. The domain must be verified in the tenant."
  type        = string
  default     = "entra-id-test-user@tiqs.net"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$", var.user_upn))
    error_message = "user_upn must look like name@domain."
  }
}

variable "user_display_name" {
  description = "Display name of the Entra user."
  type        = string
  default     = "Entra ID Test User"
}

# AWS IAM Identity Center rejects SCIM users without both names ("The attribute name is required").
variable "user_given_name" {
  description = "First name of the Entra user. Required by AWS IAM Identity Center."
  type        = string
  default     = "EntraID"

  validation {
    condition     = length(trimspace(var.user_given_name)) > 0
    error_message = "user_given_name must not be empty; AWS IAM Identity Center requires it."
  }
}

variable "user_surname" {
  description = "Last name of the Entra user. Required by AWS IAM Identity Center."
  type        = string
  default     = "TestUser"

  validation {
    condition     = length(trimspace(var.user_surname)) > 0
    error_message = "user_surname must not be empty; AWS IAM Identity Center requires it."
  }
}

variable "group_name" {
  description = "Entra security group that carries the access. SCIM copies it to AWS under the same name."
  type        = string
  default     = "CrossCloud_EntraID_Users"
}

variable "user_in_group" {
  description = "Set to false to revoke the user's access to both clouds (revocation test). The user and the group stay."
  type        = bool
  default     = true
}

variable "mfa_policy_state" {
  description = "State of the Conditional Access policy that requires MFA for the user: enabled, disabled, or enabledForReportingButNotEnforced."
  type        = string
  default     = "enabled"

  validation {
    condition     = contains(["enabled", "disabled", "enabledForReportingButNotEnforced"], var.mfa_policy_state)
    error_message = "mfa_policy_state must be enabled, disabled, or enabledForReportingButNotEnforced."
  }
}

# ---------------------------------------------------------------------------
# Five added users (10-additional-users.tf)
# new_user_1 to new_user_5 have no default, so terraform plan, apply, and destroy ask for them.
# Type the same names on every run: a different name replaces that user, and an empty value
# deletes it. To stop the prompts, set them in terraform.tfvars; set all five to "" to keep
# the added users removed (each covered user needs an Entra ID P1 or P2 license).
# ---------------------------------------------------------------------------

variable "new_user_1" {
  description = "Added user 1: username as first.last (for example jane.doe). Terraform adds the @domain of user_upn and takes the first and last names from it. Leave empty (press Enter) for no user."
  type        = string

  validation {
    condition     = trimspace(var.new_user_1) == "" || can(regex("^[a-z][a-z-]*\\.[a-z][a-z-]*$", lower(trimspace(var.new_user_1))))
    error_message = "new_user_1 must be first.last (letters and hyphens, one dot, for example jane.doe), or empty for no user."
  }
}

variable "new_user_2" {
  description = "Added user 2: username as first.last (for example jane.doe). Terraform adds the @domain of user_upn and takes the first and last names from it. Leave empty (press Enter) for no user."
  type        = string

  validation {
    condition     = trimspace(var.new_user_2) == "" || can(regex("^[a-z][a-z-]*\\.[a-z][a-z-]*$", lower(trimspace(var.new_user_2))))
    error_message = "new_user_2 must be first.last (letters and hyphens, one dot, for example jane.doe), or empty for no user."
  }
}

variable "new_user_3" {
  description = "Added user 3: username as first.last (for example jane.doe). Terraform adds the @domain of user_upn and takes the first and last names from it. Leave empty (press Enter) for no user."
  type        = string

  validation {
    condition     = trimspace(var.new_user_3) == "" || can(regex("^[a-z][a-z-]*\\.[a-z][a-z-]*$", lower(trimspace(var.new_user_3))))
    error_message = "new_user_3 must be first.last (letters and hyphens, one dot, for example jane.doe), or empty for no user."
  }
}

variable "new_user_4" {
  description = "Added user 4: username as first.last (for example jane.doe). Terraform adds the @domain of user_upn and takes the first and last names from it. Leave empty (press Enter) for no user."
  type        = string

  validation {
    condition     = trimspace(var.new_user_4) == "" || can(regex("^[a-z][a-z-]*\\.[a-z][a-z-]*$", lower(trimspace(var.new_user_4))))
    error_message = "new_user_4 must be first.last (letters and hyphens, one dot, for example jane.doe), or empty for no user."
  }
}

variable "new_user_5" {
  description = "Added user 5: username as first.last (for example jane.doe). Terraform adds the @domain of user_upn and takes the first and last names from it. Leave empty (press Enter) for no user."
  type        = string

  validation {
    condition     = trimspace(var.new_user_5) == "" || can(regex("^[a-z][a-z-]*\\.[a-z][a-z-]*$", lower(trimspace(var.new_user_5))))
    error_message = "new_user_5 must be first.last (letters and hyphens, one dot, for example jane.doe), or empty for no user."
  }
}

variable "revoked_new_users" {
  description = "Usernames (first.last) of added users to remove from the group, which revokes their access to both clouds. The users stay."
  type        = list(string)
  default     = []
}

variable "scim_provision_on_demand" {
  description = "After the added users join the group, ask Entra to copy them to AWS at once (provision on demand) instead of waiting up to 40 minutes. Needs bash and the Azure CLI."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# AWS (reuses the connection from cross-cloud-iam-azure-to-aws-lab)
# ---------------------------------------------------------------------------

variable "aws_app_name" {
  description = "Display name of the existing Entra gallery app that connects to AWS IAM Identity Center (SAML and SCIM)."
  type        = string
  default     = "AWS IAM Identity Center (successor to AWS Single Sign-On)"
}

variable "aws_permission_set_name" {
  description = "Existing permission set to assign to the group."
  type        = string
  default     = "BalericaBank-Operator"
}

variable "aws_group_synced" {
  description = "Stage switch. Set to true after SCIM has copied the group to AWS. Then the group gets the permission set on the AWS account."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# Google Cloud (Workforce Identity Federation)
# ---------------------------------------------------------------------------

variable "gcp_app_name" {
  description = "Display name of the Entra app registration that Google Cloud trusts."
  type        = string
  default     = "Google Cloud Workforce Identity Federation"
}

variable "workforce_pool_id" {
  description = "Workforce pool ID: 6 to 63 lowercase letters, digits, or hyphens. A deleted pool keeps its ID for 30 days, so pick a new ID to rebuild sooner."
  type        = string
  default     = "entra-cross-cloud-pool"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,61}[a-z0-9]$", var.workforce_pool_id))
    error_message = "workforce_pool_id must be 6 to 63 lowercase letters, digits, or hyphens, starting with a letter."
  }
}

variable "workforce_provider_id" {
  description = "Workforce pool provider ID: 4 to 32 lowercase letters, digits, or hyphens."
  type        = string
  default     = "entra-oidc"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,30}[a-z0-9]$", var.workforce_provider_id))
    error_message = "workforce_provider_id must be 4 to 32 lowercase letters, digits, or hyphens, starting with a letter."
  }
}

variable "gcp_role" {
  description = "Role the group gets on the Google Cloud project. roles/editor is read and write access, without the right to grant access to others."
  type        = string
  default     = "roles/editor"
}

# ---------------------------------------------------------------------------
# Server login test (12-vm-login-test.tf)
# ---------------------------------------------------------------------------

variable "vm_login_test" {
  description = "Set to true to create a small Google Cloud VM that the Entra group can open a shell on. Set it back to false and apply to delete the VM."
  type        = bool
  default     = false
}

variable "vm_login_zone" {
  description = "Zone of the server login test VM."
  type        = string
  default     = "us-central1-a"
}

# ---------------------------------------------------------------------------
# AI agent (11-ai-agent.tf)
# ---------------------------------------------------------------------------

variable "ai_agent_app_name" {
  description = "Display name of the Entra app that the read-only AI audit agent signs in with."
  type        = string
  default     = "CrossCloud AI Audit Agent"
}

variable "ai_agent_enabled" {
  description = "Set to false to stop the AI agent: Entra refuses its sign-ins. The app and its permissions stay."
  type        = bool
  default     = true
}

variable "ai_agent_secret_days" {
  description = "Days until the AI agent's client secret expires. The first apply after that makes a new one."
  type        = number
  default     = 30

  validation {
    condition     = var.ai_agent_secret_days >= 1 && var.ai_agent_secret_days <= 90
    error_message = "ai_agent_secret_days must be 1 to 90."
  }
}
