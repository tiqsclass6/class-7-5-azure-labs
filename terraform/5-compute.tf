data "google_compute_image" "windows" {
  family  = "windows-2025"
  project = "windows-cloud"
}

# Gate 1. No service account is attached, because nothing in this lab calls a GCP API from the VM.
# The default one could let anyone signed in to the VM read the project's storage, including Terraform state.
# https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance
resource "google_compute_instance" "server" {
  name                = var.vm_name
  zone                = var.zone
  machine_type        = var.machine_type
  tags                = [local.rdp_tag]
  desired_status      = var.vm_running ? "RUNNING" : "TERMINATED"
  deletion_protection = var.protect_vm

  boot_disk {
    initialize_params {
      image = data.google_compute_image.windows.self_link
      size  = 50
      type  = "pd-balanced"
    }
  }

  network_interface {
    network    = var.network
    subnetwork = var.subnetwork

    # An empty block gives the VM a temporary external IP.
    access_config {}
  }

  shielded_instance_config {
    enable_secure_boot          = false
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  lifecycle {
    ignore_changes = [
      # A newer Windows image must not replace a server that is already joined to Arc and Entra.
      boot_disk[0].initialize_params[0].image,
      # gcloud compute reset-windows-password stores its key exchange here.
      metadata,
    ]
  }

  # A destroy removes the VM first, so a protected VM also keeps the rest of the lab.
  depends_on = [google_compute_firewall.rdp, azurerm_resource_group.arc]
}
