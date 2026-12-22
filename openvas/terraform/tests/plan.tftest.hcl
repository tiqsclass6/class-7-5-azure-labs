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
