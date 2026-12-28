# Optional server login test (vm_login_test = true): a small Ubuntu VM on Google Cloud that
# the Entra group can open a shell on, with the same Entra sign-in and MFA as the console.
#   - No external IP. SSH arrives only through Identity-Aware Proxy (IAP).
#   - No SSH keys to manage: OS Login gives the federated user a short-lived certificate.
#   - The Linux username comes from the Entra sign-in name and object ID (google.posix_username, 8-gcp-workforce.tf).
#   - The VM has no service account, so a shell on it gives no Google Cloud access.
# https://docs.cloud.google.com/compute/docs/oslogin/manage-oslogin-in-an-org (Preview for workforce users)

locals {
  vm_login = var.vm_login_test ? 1 : 0
}

# Left on at destroy: other work in this project may use these APIs.
resource "google_project_service" "vm_login" {
  for_each = var.vm_login_test ? toset(["compute.googleapis.com", "iap.googleapis.com", "oslogin.googleapis.com"]) : []

  project            = var.gcp_project_id
  service            = each.value
  disable_on_destroy = false
}

# A network of its own, so the test does not touch the networks of other labs.
resource "google_compute_network" "vm_login" {
  count = local.vm_login

  name                    = "entra-login-test"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.vm_login]
}

resource "google_compute_subnetwork" "vm_login" {
  count = local.vm_login

  name          = "entra-login-test"
  region        = join("-", slice(split("-", var.vm_login_zone), 0, 2))
  network       = google_compute_network.vm_login[0].id
  ip_cidr_range = "10.70.0.0/28"
}

# The only inbound rule. 35.235.240.0/20 is the range IAP connects from.
# https://docs.cloud.google.com/iap/docs/using-tcp-forwarding
resource "google_compute_firewall" "vm_login_iap" {
  count = local.vm_login

  name          = "entra-login-test-iap-ssh"
  network       = google_compute_network.vm_login[0].id
  direction     = "INGRESS"
  source_ranges = ["35.235.240.0/20"]
  description   = "SSH through Identity-Aware Proxy only"

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_instance" "vm_login" {
  count = local.vm_login

  name         = "entra-login-test"
  description  = "Server login test for the Entra group (no external IP)"
  machine_type = "e2-micro"
  zone         = var.vm_login_zone

  boot_disk {
    initialize_params {
      image = "projects/ubuntu-os-cloud/global/images/family/ubuntu-2404-lts-amd64"
      size  = 10
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.vm_login[0].id
    # no access_config: internal IP only
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }
}

# Both roles are on this one VM, not the project. osLogin gives a normal shell, but the
# group's project-wide roles/editor includes compute.instances.osAdminLogin, so its users get sudo.
resource "google_compute_instance_iam_member" "vm_login" {
  count = local.vm_login

  zone          = google_compute_instance.vm_login[0].zone
  instance_name = google_compute_instance.vm_login[0].name
  role          = "roles/compute.osLogin"
  member        = local.gcp_group_principal

  depends_on = [google_iam_workforce_pool_provider.entra]
}

resource "google_iap_tunnel_instance_iam_member" "vm_login" {
  count = local.vm_login

  zone     = google_compute_instance.vm_login[0].zone
  instance = google_compute_instance.vm_login[0].name
  role     = "roles/iap.tunnelResourceAccessor"
  member   = local.gcp_group_principal

  depends_on = [google_iam_workforce_pool_provider.entra]
}

# Federated users have their own console address, console.cloud.google (no .com). Sign-in refuses the .com one.
output "vm_login_test_url" {
  description = "Signs in through Entra and opens the test VM's page in the console. Choose SSH there."
  value = var.vm_login_test ? join("", [
    "https://auth.cloud.google/signin/${local.workforce_provider_path}?continueUrl=",
    urlencode("https://console.cloud.google/compute/instancesDetail/zones/${var.vm_login_zone}/instances/entra-login-test?project=${var.gcp_project_id}")
  ]) : "Off. Set vm_login_test = true and apply."
}
