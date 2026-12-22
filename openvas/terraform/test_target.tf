# Optional scan target for the lab (create_test_target = true): a small
# Ubuntu VM running nginx at a fixed internal IP in the scanner subnet.
# No external IP; the only inbound rule allows the scan VM's service account.
# Put its address (output test_target_ip, as /32) in scan_targets.

locals {
  test_target_ip = var.test_target_ip != "" ? var.test_target_ip : cidrhost(local.subnet_cidr, 10)
}

# Identity for the firewall rule only: no roles, and the VM gets no API scopes.
resource "google_service_account" "test_target" {
  count        = var.create_test_target ? 1 : 0
  account_id   = "${var.name_prefix}-test-target"
  display_name = "OpenVAS lab scan target (no roles)"
  depends_on   = [google_project_service.apis]
}

resource "google_compute_instance" "test_target" {
  count        = var.create_test_target ? 1 : 0
  name         = "${var.name_prefix}-test-target"
  description  = "Lab scan target for OpenVAS (no external IP)"
  machine_type = var.test_target_machine_type
  zone         = var.zone
  tags         = ["openvas-test-target"]
  labels = {
    openvas-test-target = "true"
  }

  boot_disk {
    auto_delete = true
    initialize_params {
      image = "projects/ubuntu-os-cloud/global/images/family/ubuntu-2404-lts-amd64"
      size  = 10
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = local.subnetwork
    network_ip = local.test_target_ip
    # no access_config: internal IP only
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    startup-script         = <<-EOT
      #!/bin/bash
      # Give the scanner something to find: SSH (already running) and a web server.
      if ! command -v nginx >/dev/null; then
        apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nginx
      fi
    EOT
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  service_account {
    email  = google_service_account.test_target[0].email
    scopes = [] # no Google Cloud API access
  }

  depends_on = [google_compute_router_nat.nat]
}

resource "google_compute_firewall" "scan_to_test_target" {
  count                   = var.create_test_target ? 1 : 0
  name                    = "${var.name_prefix}-scan-to-test-target"
  network                 = local.network
  direction               = "INGRESS"
  source_service_accounts = [google_service_account.scan.email]
  target_service_accounts = [google_service_account.test_target[0].email]
  description             = "Only the OpenVAS scan VM may reach the test target"

  allow {
    protocol = "tcp"
  }
  allow {
    protocol = "udp"
  }
  allow {
    protocol = "icmp"
  }
}
