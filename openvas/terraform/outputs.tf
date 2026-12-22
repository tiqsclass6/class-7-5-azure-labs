output "mcp_url" {
  description = "Claude Code endpoint is <this>/mcp (null until images_pushed = true)"
  value       = var.images_pushed ? local.mcp_url : null
}

output "mcp_agents" {
  description = "AI agents and their roles"
  value       = var.mcp_agents
}

output "mcp_agent_tokens" {
  description = "Bearer token per AI agent. Do not print it: ../scanctl mcp-connect NAME hands it to Claude Code."
  value       = local.mcp_agent_tokens
  sensitive   = true
}

output "image_base" {
  description = "Artifact Registry path that ../build-images.sh pushes to"
  value       = local.image_base
}

output "mcp_lb_ip" {
  description = "Point mcp_domain_name's A record here (if you didn't set dns_managed_zone). The managed cert goes ACTIVE once DNS resolves."
  value       = local.use_lb ? google_compute_global_address.mcp[0].address : null
}

output "bucket" {
  value = google_storage_bucket.scans.name
}

output "token_secret" {
  value = google_secret_manager_secret.mcp_tokens.id
}

output "project_id" {
  value = var.project_id
}

output "zone" {
  value = var.zone
}

output "instance_template" {
  value = google_compute_instance_template.scan.self_link
}

output "instance_prefix" {
  value = local.instance_prefix
}

output "scanner_service_account" {
  description = "Allow inbound from this SA on target firewall rules (same VPC)."
  value       = google_service_account.scan.email
}

output "scanner_subnet_cidr" {
  description = "Allow inbound from this range on targets in peered VPCs."
  value       = local.subnet_cidr
}

output "scheduler_job" {
  value = google_cloud_scheduler_job.scan.name
}

output "test_target_ip" {
  description = "Internal IP of the lab scan target (null unless create_test_target = true). Scan it as <ip>/32."
  value       = var.create_test_target ? local.test_target_ip : null
}
