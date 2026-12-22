# The scan VM has no external IP and no inbound rules. Its source address is
# its internal IP in the scanner subnet, and its identity is the scan service
# account: allow inbound on target firewalls from that SA (same VPC) or from
# the subnet range (peered VPCs).
#
# create_network = true (the lab default) builds a dedicated VPC, subnet and
# Cloud NAT. Set it to false to attach to an existing network/subnetwork.

resource "google_compute_network" "scanner" {
  count                   = var.create_network ? 1 : 0
  name                    = "${var.name_prefix}-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.apis]
}

resource "google_compute_subnetwork" "scanner" {
  count                    = var.create_network ? 1 : 0
  name                     = "${var.name_prefix}-scanner"
  region                   = var.region
  network                  = google_compute_network.scanner[0].id
  ip_cidr_range            = var.scanner_subnet_cidr
  private_ip_google_access = true
}

data "google_compute_subnetwork" "existing" {
  count     = var.create_network ? 0 : 1
  self_link = var.subnetwork
}

locals {
  network     = var.create_network ? google_compute_network.scanner[0].self_link : var.network
  subnetwork  = var.create_network ? google_compute_subnetwork.scanner[0].self_link : var.subnetwork
  subnet_cidr = var.create_network ? google_compute_subnetwork.scanner[0].ip_cidr_range : data.google_compute_subnetwork.existing[0].ip_cidr_range
  create_nat  = var.create_network || var.create_nat
}

resource "google_compute_router" "nat" {
  count   = local.create_nat ? 1 : 0
  name    = "${var.name_prefix}-nat-router"
  region  = var.region
  network = local.network
}

resource "google_compute_router_nat" "nat" {
  count                              = local.create_nat ? 1 : 0
  name                               = "${var.name_prefix}-nat"
  router                             = google_compute_router.nat[0].name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  # The scan VM pulls ~16 Greenbone images at once, and every layer download opens a
  # connection to the same registry address. The default 64 ports per VM ran out and
  # NAT dropped the rest ("dial tcp ...:443: i/o timeout" during docker compose up).
  enable_endpoint_independent_mapping = false
  enable_dynamic_port_allocation      = true
  min_ports_per_vm                    = 1024
  max_ports_per_vm                    = 8192

  subnetwork {
    name                    = local.subnetwork
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

resource "google_compute_firewall" "iap_ssh" {
  count                   = var.enable_iap_ssh ? 1 : 0
  name                    = "${var.name_prefix}-scan-iap-ssh"
  network                 = local.network
  direction               = "INGRESS"
  source_ranges           = ["35.235.240.0/20"] # Google IAP TCP forwarding
  target_service_accounts = [google_service_account.scan.email]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}
