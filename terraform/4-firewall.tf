# Gate 1. RDP from one address only.
# GCP allow rules add up, so this rule cannot narrow a broader one such as default-allow-rdp.
# scripts/preflight.sh checks for that.
# https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall
resource "google_compute_firewall" "rdp" {
  name          = "seir-allow-rdp"
  network       = var.network
  direction     = "INGRESS"
  source_ranges = [var.rdp_source_cidr]
  target_tags   = [local.rdp_tag]

  allow {
    protocol = "tcp"
    ports    = ["3389"]
  }
}
