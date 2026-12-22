############################
# Service accounts
############################

resource "google_service_account" "scan" {
  account_id   = "${var.name_prefix}-scan-vm"
  display_name = "OpenVAS scan VM"
  depends_on   = [google_project_service.apis]
}

resource "google_service_account" "mcp" {
  account_id   = "${var.name_prefix}-mcp"
  display_name = "OpenVAS MCP server"
  depends_on   = [google_project_service.apis]
}

resource "google_service_account" "scheduler" {
  account_id   = "${var.name_prefix}-scheduler"
  display_name = "OpenVAS monthly scan trigger"
  depends_on   = [google_project_service.apis]
}

############################
# Scan VM: write logs, read/write its bucket objects, pull runner image, delete itself
############################

resource "google_project_iam_member" "scan_logs" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = google_service_account.scan.member
}

# The scan VM touches the networks it scans, so it gets only what it needs per
# prefix. It can never write config/ (the compose file every later scan VM
# runs) or create requests/ (other scans' targets).
locals {
  scans_objects = "projects/_/buckets/${google_storage_bucket.scans.name}/objects"
}

# config/compose.yaml and config/defaults.env: read only.
resource "google_storage_bucket_iam_member" "scan_config_read" {
  bucket = google_storage_bucket.scans.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.scan.member
  condition {
    title      = "config-read-only"
    expression = "resource.name.startsWith(\"${local.scans_objects}/config/\")"
  }
}

# requests/<scan>.env and .stop: read, and delete when the scan ends. No create.
resource "google_project_iam_custom_role" "scan_request_reader" {
  role_id     = replace("${var.name_prefix}_scan_request_reader", "-", "_")
  title       = "OpenVAS scan VM: read and clear scan requests"
  permissions = ["storage.objects.get", "storage.objects.delete"]
  depends_on  = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "scan_requests" {
  bucket = google_storage_bucket.scans.name
  role   = google_project_iam_custom_role.scan_request_reader.id
  member = google_service_account.scan.member
  condition {
    title      = "requests-read-delete"
    expression = "resource.name.startsWith(\"${local.scans_objects}/requests/\")"
  }
}

# status/ heartbeats and reports/ results: write (overwrite needs delete too).
resource "google_storage_bucket_iam_member" "scan_results" {
  bucket = google_storage_bucket.scans.name
  role   = "roles/storage.objectUser"
  member = google_service_account.scan.member
  condition {
    title      = "status-and-reports"
    expression = "resource.name.startsWith(\"${local.scans_objects}/status/\") || resource.name.startsWith(\"${local.scans_objects}/reports/\")"
  }
}

resource "google_artifact_registry_repository_iam_member" "scan_pull" {
  location   = var.region
  repository = google_artifact_registry_repository.images.name
  role       = "roles/artifactregistry.reader"
  member     = google_service_account.scan.member
}

resource "google_project_iam_custom_role" "scan_self_delete" {
  role_id     = replace("${var.name_prefix}_scan_self_delete", "-", "_")
  title       = "OpenVAS scan VM self-delete"
  permissions = ["compute.instances.delete", "compute.instances.get"]
  depends_on  = [google_project_service.apis]
}

# Only scan VMs (by name prefix) can be deleted by the scan VM identity.
resource "google_project_iam_member" "scan_self_delete" {
  project = var.project_id
  role    = google_project_iam_custom_role.scan_self_delete.id
  member  = google_service_account.scan.member
  condition {
    title      = "scan-vms-only"
    expression = "resource.name.startsWith(\"projects/${var.project_id}/zones/${var.zone}/instances/${local.instance_prefix}-\")"
  }
}

############################
# Launchers (MCP server and Cloud Scheduler): create, read, and delete scan VMs
#
# Two custom roles instead of roles/compute.instanceAdmin.v1, which would also let the
# AI agents' server change or delete every other VM in the project (the test target too).
############################

# Changes to VMs and their boot disks: only names that start with openvas-scan-.
resource "google_project_iam_custom_role" "scan_launcher" {
  role_id = replace("${var.name_prefix}_scan_launcher", "-", "_")
  title   = "OpenVAS launcher: create and delete scan VMs"
  permissions = [
    "compute.disks.create",
    "compute.instances.create",
    "compute.instances.delete",
    "compute.instances.get",
    # Checked when a new VM has labels, metadata, tags, or a service account.
    "compute.instances.setLabels",
    "compute.instances.setMetadata",
    "compute.instances.setServiceAccount",
    "compute.instances.setTags",
  ]
  depends_on = [google_project_service.apis]
}

# What a launch reads or attaches to. These are not VMs, so a VM name condition cannot apply.
resource "google_project_iam_custom_role" "scan_launch_context" {
  role_id = replace("${var.name_prefix}_scan_launch_context", "-", "_")
  title   = "OpenVAS launcher: list VMs, use the template and subnet"
  permissions = [
    "compute.instanceTemplates.useReadOnly",
    "compute.instances.list",
    "compute.subnetworks.use",
    "compute.zoneOperations.get",
  ]
  depends_on = [google_project_service.apis]
}

locals {
  launchers = {
    mcp       = google_service_account.mcp.member
    scheduler = google_service_account.scheduler.member
  }
  zone_path = "projects/${var.project_id}/zones/${var.zone}"
}

resource "google_project_iam_member" "launcher_scan_vms" {
  for_each = local.launchers
  project  = var.project_id
  role     = google_project_iam_custom_role.scan_launcher.id
  member   = each.value
  condition {
    title      = "scan-vms-only"
    expression = "resource.name.startsWith(\"${local.zone_path}/instances/${local.instance_prefix}-\") || resource.name.startsWith(\"${local.zone_path}/disks/${local.instance_prefix}-\")"
  }
}

resource "google_project_iam_member" "launcher_context" {
  for_each = local.launchers
  project  = var.project_id
  role     = google_project_iam_custom_role.scan_launch_context.id
  member   = each.value
}

resource "google_service_account_iam_member" "launcher_act_as_scan" {
  for_each           = local.launchers
  service_account_id = google_service_account.scan.name
  role               = "roles/iam.serviceAccountUser"
  member             = each.value
}

############################
# MCP server (used by AI agents): read the bucket, write scan requests, read token
# hashes, sign URLs as itself, pull its image
############################

resource "google_storage_bucket_iam_member" "mcp_read" {
  bucket = google_storage_bucket.scans.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.mcp.member
}

# requests/<scan>.env and .stop. The MCP server cannot write config/ (what scan VMs
# run), status/, or reports/, so an agent cannot alter a report.
resource "google_project_iam_custom_role" "scan_request_writer" {
  role_id     = replace("${var.name_prefix}_scan_request_writer", "-", "_")
  title       = "OpenVAS MCP server: write and clear scan requests"
  permissions = ["storage.objects.create", "storage.objects.delete"]
  depends_on  = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "mcp_requests" {
  bucket = google_storage_bucket.scans.name
  role   = google_project_iam_custom_role.scan_request_writer.id
  member = google_service_account.mcp.member
  condition {
    title      = "requests-write"
    expression = "resource.name.startsWith(\"${local.scans_objects}/requests/\")"
  }
}

resource "google_secret_manager_secret_iam_member" "mcp_tokens" {
  secret_id = google_secret_manager_secret.mcp_tokens.id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.mcp.member
}

# V4 signed URLs from Cloud Run go through IAM signBlob on our own SA.
resource "google_service_account_iam_member" "mcp_sign_self" {
  service_account_id = google_service_account.mcp.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = google_service_account.mcp.member
}

resource "google_artifact_registry_repository_iam_member" "mcp_pull" {
  location   = var.region
  repository = google_artifact_registry_repository.images.name
  role       = "roles/artifactregistry.reader"
  member     = google_service_account.mcp.member
}
