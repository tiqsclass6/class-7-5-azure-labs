terraform {
  required_version = ">= 1.10"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.20, < 8.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region

  # Charge API quota to the scanner project, not the quota project in the
  # Application Default Credentials (class-6-5-tiqs), so OpenVAS needs no APIs
  # enabled anywhere else. Runbook 13.1 enables Service Usage first.
  billing_project       = var.project_id
  user_project_override = true

  default_labels = {
    project    = "openvas"
    managed-by = "terraform"
  }
}

data "google_project" "this" {
  project_id = var.project_id
}

locals {
  registry        = "${var.region}-docker.pkg.dev"
  image_base      = "${local.registry}/${var.project_id}/${var.artifact_registry_repo}"
  instance_prefix = "${var.name_prefix}-scan"
}
