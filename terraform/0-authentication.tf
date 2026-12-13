terraform {
  required_version = ">= 1.10.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

# Uses the Application Default Credentials login.
provider "google" {
  project = var.project_id
  region  = local.region
  zone    = var.zone

  add_terraform_attribution_label = false
}

# Uses the Azure CLI login. Provider registration is off so that a plan changes nothing in Azure.
# scripts/preflight.sh lists any provider that still needs registering.
provider "azurerm" {
  subscription_id                 = var.subscription_id
  tenant_id                       = var.tenant_id
  resource_provider_registrations = "none"

  features {}
}
