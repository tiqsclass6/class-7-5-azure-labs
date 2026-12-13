# Takes over a lab that was built by hand, instead of building a new one.
# Active only when import_existing is true. After the first apply these blocks do nothing.
import {
  for_each = var.import_existing ? toset(["existing"]) : toset([])
  to       = google_compute_instance.server
  id       = "projects/${var.project_id}/zones/${var.zone}/instances/${var.vm_name}"
}

import {
  for_each = var.import_existing ? toset(["existing"]) : toset([])
  to       = google_compute_firewall.rdp
  id       = "projects/${var.project_id}/global/firewalls/seir-allow-rdp"
}

import {
  for_each = var.import_existing ? toset(["existing"]) : toset([])
  to       = azurerm_resource_group.arc
  id       = "/subscriptions/${var.subscription_id}/resourceGroups/${var.resource_group_name}"
}
