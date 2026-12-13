variable "project_id" {
  description = "GCP project ID for the VM and the firewall rule."
  type        = string
}

variable "subscription_id" {
  description = "Azure subscription ID for the Arc resource group."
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

variable "rdp_source_cidr" {
  description = "Your workstation's public IPv4 address with /32. The only address allowed to reach RDP."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.rdp_source_cidr)) && endswith(var.rdp_source_cidr, "/32")
    error_message = "rdp_source_cidr must be one IPv4 address ending in /32, for example 203.0.113.25/32."
  }
}

variable "zone" {
  description = "GCP zone for the VM. The gate documents and verifiers assume us-central1-a."
  type        = string
  default     = "us-central1-a"
}

variable "network" {
  description = "Existing VPC network for the VM."
  type        = string
  default     = "default"
}

variable "subnetwork" {
  description = "Existing subnet for the VM, in the zone's region."
  type        = string
  default     = "default"
}

variable "vm_name" {
  description = "VM name. It also becomes the Windows hostname, the Arc machine name, and the Entra device name."
  type        = string
  default     = "seir-crosscloud-01"
}

variable "machine_type" {
  description = "GCP machine type."
  type        = string
  default     = "e2-standard-2"
}

variable "vm_running" {
  description = "Set to false to stop the VM and pause compute charges. The disk is still billed."
  type        = bool
  default     = true
}

variable "protect_vm" {
  description = "Blocks deletion of the VM by Terraform, gcloud, and the console. Set to false and apply before a destroy."
  type        = bool
  default     = true
}

variable "import_existing" {
  description = "Set to true to take over a lab that was built by hand, instead of building a new one."
  type        = bool
  default     = false
}

variable "resource_group_name" {
  description = "Azure resource group for the Arc machine."
  type        = string
  default     = "SEIR-ARC-RG"
}

variable "location" {
  description = "Azure region for the resource group and the Arc machine."
  type        = string
  default     = "eastus"
}
