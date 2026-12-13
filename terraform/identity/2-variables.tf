variable "subscription_id" {
  description = "Azure subscription ID that holds the Arc machine."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id must be a GUID."
  }
}

variable "tenant_id" {
  description = "Microsoft Entra tenant ID of the Azure subscription."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.tenant_id))
    error_message = "tenant_id must be a GUID."
  }
}

# No default on purpose. If a run fell back to a lower gate, it would delete the user and the group.
variable "gate" {
  description = "The gate to build up to, from 3 to 7. Raise it one gate at a time."
  type        = number

  validation {
    condition     = contains([3, 4, 5, 6, 7], var.gate)
    error_message = "gate must be 3, 4, 5, 6, or 7."
  }
}

variable "user_upn" {
  description = "Sign-in name of the lab user, on a verified custom domain (Gate 4)."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.user_upn))
    error_message = "user_upn must look like name@example.com."
  }
}

variable "user_display_name" {
  description = "Display name of the lab user. Only used when Terraform creates the user."
  type        = string
  default     = "Chewbacca"
}

variable "create_user" {
  description = "Set to false if the lab user already exists. Terraform then only looks the user up."
  type        = bool
  default     = true
}

variable "import_existing" {
  description = "Set to true to take over a lab that was built by hand. It must be at gate 7 the first time."
  type        = bool
  default     = false

  validation {
    condition     = !(var.import_existing && var.create_user)
    error_message = "Set create_user to false when import_existing is true. The user already exists."
  }
}

variable "user_in_group" {
  description = "Group membership for the Gate 6 test: true, then false, then true again."
  type        = bool
  default     = true
}

variable "group_name" {
  description = "Entra security group that receives the login role (Gate 6)."
  type        = string
  default     = "SEIR_ARC_Users"
}

variable "arc_machine_name" {
  description = "Name of the Arc machine created by scripts/connect_arc.ps1."
  type        = string
  default     = "seir-crosscloud-01"
}

variable "resource_group_name" {
  description = "Azure resource group that holds the Arc machine."
  type        = string
  default     = "SEIR-ARC-RG"
}
