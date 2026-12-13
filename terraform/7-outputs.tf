output "vm" {
  description = "VM details for Gate 1."

  value = {
    name   = google_compute_instance.server.name
    zone   = google_compute_instance.server.zone
    status = google_compute_instance.server.current_status
  }

  # Any other workspace has its own empty state, so Terraform would try to build the lab again.
  precondition {
    condition     = terraform.workspace == "root"
    error_message = "Wrong workspace. Run: terraform workspace select root"
  }
}

output "external_ip" {
  description = "Address for RDP. It changes each time the VM is stopped and started."
  value       = google_compute_instance.server.network_interface[0].access_config[0].nat_ip
}

output "reset_password_command" {
  description = "Creates the local Windows administrator (Gate 1.14). Do not capture its output."
  value       = "gcloud compute reset-windows-password ${google_compute_instance.server.name} --project=${var.project_id} --zone=${var.zone} --user=seir-local-admin"
}

output "next_steps" {
  description = "What to do after apply."
  value       = "Create the local administrator, then connect the server to Azure Arc. See terraform/README.md from step 4."
}
