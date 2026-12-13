variable "expected_account_id" {
  description = "12-digit ID of the lab AWS account. The run stops if the AWS login is for another account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "expected_account_id must be exactly 12 digits."
  }
}

variable "expected_tenant_id" {
  description = "Microsoft Entra tenant ID."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.expected_tenant_id))
    error_message = "expected_tenant_id must be a GUID."
  }
}

variable "region" {
  description = "Region of the IAM Identity Center instance and the lab."
  type        = string
  default     = "us-east-1"
}

variable "entra_app_name" {
  description = "Display name of the Entra gallery app created by hand in Gate 04."
  type        = string
  default     = "AWS IAM Identity Center (successor to AWS Single Sign-On)"
}

variable "assign_groups_to_app" {
  description = "Set to true after the Gate 04 gallery app exists. Assigns the three groups to it (Gate 07)."
  type        = bool
  default     = false
}

variable "create_operator_access" {
  description = "Set to true after SCIM has synced the groups to AWS. Creates the permission set and its assignment (Gate 09)."
  type        = bool
  default     = false
}
