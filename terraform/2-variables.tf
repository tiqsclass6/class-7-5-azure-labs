variable "expected_account_id" {
  description = "12-digit ID of the lab AWS account. The run stops if the AWS login is for another account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "expected_account_id must be exactly 12 digits."
  }
}

variable "region" {
  description = "AWS region for the lab. The checker and the gate documents assume us-east-1."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Prefix for the Name tags on network resources."
  type        = string
  default     = "balerica"
}

variable "network_prefix" {
  description = "First two octets of the VPC CIDR. The VPC is <prefix>.0.0/16."
  type        = string
  default     = "10.20"

  validation {
    condition     = can(cidrhost("${var.network_prefix}.0.0/16", 0))
    error_message = "network_prefix must be two octets, for example 10.20."
  }
}

variable "allowed_cidr" {
  description = "Optional CIDR allowed to reach ports 22, 80, and 8000. Empty adds no inbound rules."
  type        = string
  default     = ""

  validation {
    condition     = var.allowed_cidr == "" || (can(cidrnetmask(var.allowed_cidr)) && !endswith(var.allowed_cidr, "/0"))
    error_message = "allowed_cidr must be empty or a specific IPv4 CIDR. A /0 range is refused."
  }
}

variable "directory_name" {
  description = "DNS name of the AWS Managed Microsoft AD directory."
  type        = string
  default     = "corp.balericabank.com"
}

variable "directory_short_name" {
  description = "NetBIOS name of the directory."
  type        = string
  default     = "BALBANK"
}

variable "ec2_role_name" {
  description = "Name of the EC2 workload role and its instance profile."
  type        = string
  default     = "BalericaLegacyBankEC2Role"
}
