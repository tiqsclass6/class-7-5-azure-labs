# Offline plan tests: a mock Google provider, no credentials, no cloud calls.
#   cd openvas/terraform && terraform init -backend=false && terraform test

mock_provider "google" {}

# Pin every value the runs depend on, so a local terraform.tfvars or images.auto.tfvars
# (for example images_pushed = true after a deploy) cannot change the results.
variables {
  project_id         = "lab-openvas-test"
  scan_targets       = ["10.60.0.10/32"]
  images_pushed      = false
  runner_image_tag   = ""
  mcp_image_tag      = ""
  mcp_domain_name    = ""
  create_test_target = false
  schedule_enabled   = false
  mcp_agents         = {}
}

run "stage1_defaults" {
  command = plan

  # Image pulls open hundreds of connections to one registry; 64 NAT ports per VM is not enough.
  assert {
    condition     = google_compute_router_nat.nat[0].enable_dynamic_port_allocation && google_compute_router_nat.nat[0].min_ports_per_vm >= 1024
    error_message = "Cloud NAT needs dynamic port allocation with at least 1024 ports per VM for the image pulls."
  }

  # A single stalled download from Greenbone's registry must not end the run.
  assert {
    condition     = strcontains(google_compute_instance_template.scan.metadata["startup-script"], "docker compose pull") && strcontains(google_compute_instance_template.scan.metadata["startup-script"], "PULL_TRIES")
    error_message = "files/startup.sh must pull the images with retries before docker compose up."
  }

  # CRLF in these files breaks the scan VM: "#!/bin/bash\r" cannot run, and env values end in "\r".
  assert {
    condition     = !strcontains(google_compute_instance_template.scan.metadata["startup-script"], "\r")
    error_message = "files/startup.sh has Windows line endings (CRLF); convert it to LF."
  }
  assert {
    condition     = !strcontains(nonsensitive(google_storage_bucket_object.compose.content), "\r") && !strcontains(nonsensitive(google_storage_bucket_object.defaults.content), "\r")
    error_message = "A files/*.tftpl template has Windows line endings (CRLF); convert it to LF."
  }

  assert {
    condition     = length(google_cloud_run_v2_service.mcp) == 0
    error_message = "Stage 1 must not create the Cloud Run service."
  }
  assert {
    condition     = google_cloud_scheduler_job.scan.paused
    error_message = "The monthly scan job must be paused by default."
  }
  assert {
    condition     = length(google_compute_instance.test_target) == 0
    error_message = "The test target must be off by default."
  }
}

run "stage1_with_domain" {
  command = plan
  variables {
    mcp_domain_name   = "mcp.example.net"
    mcp_allowed_cidrs = ["203.0.113.10/32"]
  }

  assert {
    condition     = length(google_compute_region_network_endpoint_group.mcp) == 0
    error_message = "The load balancer must wait for stage 2."
  }
}

run "stage2_with_domain" {
  command = plan
  variables {
    images_pushed     = true
    runner_image_tag  = "20261221-000000"
    mcp_image_tag     = "20261221-000000"
    mcp_domain_name   = "mcp.example.net"
    mcp_allowed_cidrs = ["203.0.113.10/32"]
  }

  assert {
    condition     = length(google_cloud_run_v2_service.mcp) == 1 && length(google_compute_region_network_endpoint_group.mcp) == 1
    error_message = "Stage 2 with a domain must create Cloud Run and the load balancer."
  }
  # A slow cold start once took longer than 30 seconds and failed the deploy.
  assert {
    condition     = google_cloud_run_v2_service.mcp[0].template[0].containers[0].startup_probe[0].period_seconds * google_cloud_run_v2_service.mcp[0].template[0].containers[0].startup_probe[0].failure_threshold >= 60
    error_message = "The MCP server needs at least 60 seconds to start."
  }
}

run "stage2_needs_image_tags" {
  command = plan
  variables {
    images_pushed = true
  }
  expect_failures = [google_cloud_run_v2_service.mcp]
}

run "test_target" {
  command = plan
  variables {
    create_test_target = true
  }

  assert {
    condition     = google_compute_instance.test_target[0].network_interface[0].network_ip == "10.60.0.10"
    error_message = "The test target must be at 10.60.0.10."
  }
  assert {
    condition     = length(google_compute_instance.test_target[0].network_interface[0].access_config) == 0
    error_message = "The test target must have no external IP."
  }
}

run "scan_vm_bucket_access_by_prefix" {
  command = plan

  assert {
    condition     = strcontains(google_storage_bucket_iam_member.scan_config_read.condition[0].expression, "/objects/config/")
    error_message = "config/ access must be limited to config/."
  }
  assert {
    condition     = google_storage_bucket_iam_member.scan_config_read.role == "roles/storage.objectViewer"
    error_message = "The scan VM must only read config/."
  }
  assert {
    condition     = !strcontains(google_storage_bucket_iam_member.scan_results.condition[0].expression, "/config/") && !strcontains(google_storage_bucket_iam_member.scan_results.condition[0].expression, "/requests/")
    error_message = "Write access must not reach config/ or requests/."
  }
}

# AI agents reach Google Cloud only through the MCP server's service account.
run "launchers_reach_only_scan_vms" {
  command = plan
  variables {
    create_test_target = true
  }

  assert {
    condition     = alltrue([for m in google_project_iam_member.launcher_scan_vms : length(m.condition) == 1 && strcontains(m.condition[0].expression, "/instances/openvas-scan-")])
    error_message = "Creating and deleting VMs must be limited to names that start with openvas-scan-."
  }
  assert {
    condition     = !startswith(google_compute_instance.test_target[0].name, "openvas-scan-")
    error_message = "The test target's name must not match the scan VM condition."
  }
  assert {
    condition = length(setsubtract(google_project_iam_custom_role.scan_launch_context.permissions, [
      "compute.instanceTemplates.useReadOnly", "compute.instances.list", "compute.subnetworks.use", "compute.zoneOperations.get",
    ])) == 0
    error_message = "The role without a name condition must not gain permissions that change VMs."
  }
}

run "mcp_server_writes_only_requests" {
  command = plan

  assert {
    condition     = google_storage_bucket_iam_member.mcp_read.role == "roles/storage.objectViewer"
    error_message = "The MCP server must only read the bucket as a whole."
  }
  assert {
    condition     = strcontains(google_storage_bucket_iam_member.mcp_requests.condition[0].expression, "/objects/requests/") && !strcontains(google_storage_bucket_iam_member.mcp_requests.condition[0].expression, "||")
    error_message = "The MCP server must write only under requests/."
  }
}

# Applies with the mock provider, so the generated tokens are known. Only the secret is
# applied: the mock's made-up account names are not valid IAM members.
run "agent_tokens_are_stored_as_hashes" {
  command = apply
  plan_options {
    target = [google_secret_manager_secret_version.mcp_tokens]
  }
  variables {
    mcp_agents = {
      "agent-viewer"   = "viewer"
      "agent-operator" = "operator"
    }
  }

  assert {
    condition     = nonsensitive(!strcontains(google_secret_manager_secret_version.mcp_tokens.secret_data, "ovm_"))
    error_message = "Secret Manager must hold hashes, never the tokens."
  }
  assert {
    condition = nonsensitive(alltrue([
      for name, role in var.mcp_agents :
      jsondecode(google_secret_manager_secret_version.mcp_tokens.secret_data).users[name].role == role &&
      jsondecode(google_secret_manager_secret_version.mcp_tokens.secret_data).users[name].sha256 == sha256(output.mcp_agent_tokens[name])
    ]))
    error_message = "Each agent must be stored with its role and the hash of its own token."
  }
}

run "agent_role_must_be_known" {
  command = plan
  variables {
    mcp_agents = { "agent-x" = "admin" }
  }
  expect_failures = [var.mcp_agents]
}
