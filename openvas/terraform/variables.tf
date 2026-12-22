############################
# Placement
############################

variable "project_id" {
  description = "GCP project. A dedicated project for the scanner is strongly recommended (keeps IAM blast radius small)."
  type        = string
}

variable "region" {
  type    = string
  default = "us-central1"
}

variable "zone" {
  description = "Zone the scan VM runs in (must be in region)."
  type        = string
  default     = "us-central1-a"
}

variable "name_prefix" {
  description = "Prefix for resource names. Must match gcp/bootstrap."
  type        = string
  default     = "openvas"
}

variable "create_network" {
  description = "Create a dedicated VPC, scanner subnet and Cloud NAT (lab default). Set false to use `network` and `subnetwork` instead."
  type        = bool
  default     = true
}

variable "scanner_subnet_cidr" {
  description = "Range for the scanner subnet when create_network = true."
  type        = string
  default     = "10.60.0.0/24"
}

variable "network" {
  description = "Existing VPC network self link (only when create_network = false). It must route to every target VPC (peering, NCC or VPN between VPCs)."
  type        = string
  default     = ""
}

variable "subnetwork" {
  description = "Existing subnetwork self link for the scan VM (only when create_network = false; no external IP, so it needs Cloud NAT for image pulls)."
  type        = string
  default     = ""
}

variable "create_nat" {
  description = "Create a Cloud Router + Cloud NAT on an existing `network` (always created when create_network = true)."
  type        = bool
  default     = false
}

variable "enable_iap_ssh" {
  description = "Allow SSH to scan VMs through IAP (for debugging: gcloud compute ssh --tunnel-through-iap)."
  type        = bool
  default     = false
}

variable "artifact_registry_repo" {
  description = "Artifact Registry Docker repository (created in apis.tf)."
  type        = string
  default     = "openvas"
}

############################
# Scan definition (same meaning as on AWS)
############################

variable "scan_targets" {
  type = list(string)
  validation {
    condition     = length(var.scan_targets) > 0
    error_message = "Provide at least one scan target."
  }
}

variable "scan_exclude_hosts" {
  type    = list(string)
  default = []
}

variable "alive_test" {
  type    = string
  default = "ICMP & TCP-ACK Service Ping"
}

variable "scan_config_id" {
  type    = string
  default = "daba56c8-73ec-11df-a475-002264764cea" # Full and fast
}

variable "port_list_id" {
  type    = string
  default = "33d0cd82-57c6-11e1-8ed1-406186ea4fc5" # All IANA assigned TCP
}

variable "max_hosts" {
  type    = number
  default = 20
}

variable "max_checks" {
  type    = number
  default = 4
}

variable "max_scan_hours" {
  description = "Runner stops the scan after this long and uploads a partial report. Lab default: 6 (upstream: 168)."
  type        = number
  default     = 6
}

variable "feed_wait_hours" {
  description = "How long the runner waits for the vulnerability feeds to load (usually 1-3 h). Lab default: 4 (upstream: 8)."
  type        = number
  default     = 4
}

variable "min_qod" {
  type    = number
  default = 70
}

############################
# Scan VM
############################

variable "machine_type" {
  type    = string
  default = "e2-standard-4" # 4 vCPU / 16 GB
}

variable "disk_size_gb" {
  type    = number
  default = 100
}

variable "use_spot" {
  description = "Spot VMs cost ~60-90% less but can be preempted mid-scan (the partial work is lost)."
  type        = bool
  default     = false
}

variable "keep_vm_on_failure" {
  description = "Keep a VM whose runner failed (exit 1) for debugging. It is still deleted at max run duration."
  type        = bool
  default     = false
}

variable "greenbone_image_tag" {
  type    = string
  default = "stable"
}

variable "feed_release" {
  type    = string
  default = "24.10"
}

variable "images_pushed" {
  description = "Stage switch. false: create everything except the Cloud Run MCP server. Run ../build-images.sh, then set true and apply again."
  type        = bool
  default     = false
}

variable "runner_image_tag" {
  description = "Written to images.auto.tfvars by ../build-images.sh."
  type        = string
  default     = ""
}

variable "mcp_image_tag" {
  description = "Written to images.auto.tfvars by ../build-images.sh."
  type        = string
  default     = ""
}

############################
# Schedule
############################

variable "schedule_enabled" {
  description = "Run the monthly scheduled scan. Lab default: false (the job is created paused; start scans by hand)."
  type        = bool
  default     = false
}

variable "schedule_cron" {
  description = "Cloud Scheduler cron (unix format). Default: 02:00 on the 1st of each month."
  type        = string
  default     = "0 2 1 * *"
}

variable "schedule_timezone" {
  type    = string
  default = "America/Chicago"
}

############################
# MCP server
############################

variable "mcp_agents" {
  description = "AI agents that may use the MCP server, as name = role. viewer reads scan status and reports; operator can also start and stop scans. See agents.tf."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for name in keys(var.mcp_agents) : can(regex("^[A-Za-z0-9._@-]{1,64}$", name))])
    error_message = "Agent names: 1 to 64 letters, digits, or . _ @ - characters."
  }
  validation {
    condition     = alltrue([for role in values(var.mcp_agents) : contains(["viewer", "operator"], role)])
    error_message = "Each agent's role must be viewer or operator."
  }
}

variable "mcp_domain_name" {
  description = "Optional. If set, the MCP server sits behind a global HTTPS load balancer with a Google-managed cert and a Cloud Armor IP allowlist. If empty, users connect straight to the Cloud Run URL (token auth only)."
  type        = string
  default     = ""
}

variable "mcp_allowed_cidrs" {
  description = "Source CIDRs allowed through Cloud Armor (required when mcp_domain_name is set)."
  type        = list(string)
  default     = []
}

variable "dns_managed_zone" {
  description = "Optional Cloud DNS managed zone name; if set, an A record for mcp_domain_name is created."
  type        = string
  default     = ""
}

variable "allowed_target_cidrs" {
  description = "Ranges MCP users may scan. Defaults to scan_targets."
  type        = list(string)
  default     = []
}

variable "max_target_addresses" {
  type    = number
  default = 262144
}

############################
# Retention
############################

variable "report_retention_days" {
  type    = number
  default = 400
}

############################
# Lab scan target (test_target.tf)
############################

variable "create_test_target" {
  description = "Create a small Ubuntu + nginx VM in the scanner subnet to scan. Off by default."
  type        = bool
  default     = false
}

variable "test_target_machine_type" {
  description = "e2-micro: one per billing account is in the free tier in us-central1, us-east1 and us-west1."
  type        = string
  default     = "e2-micro"
}

variable "test_target_ip" {
  description = "Fixed internal IP for the test target. Empty means the 10th address of the scanner subnet (10.60.0.10 by default)."
  type        = string
  default     = ""
}
