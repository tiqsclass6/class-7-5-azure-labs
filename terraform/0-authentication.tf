terraform {
  required_version = ">= 1.10.0"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
    }
  }
}

# Uses the Azure CLI login (az login --tenant <tenant>).
provider "azuread" {
  tenant_id = var.tenant_id
}

# Uses the default AWS credentials, or aws_profile when it is set.
# The run stops if the login belongs to another account.
provider "aws" {
  region              = var.aws_region
  profile             = var.aws_profile
  allowed_account_ids = [var.aws_account_id]
}

# Uses the Application Default Credentials of the Google Cloud organization admin
# (gcloud auth application-default login). Workforce pools belong to the organization,
# so their API calls are billed to the lab project as the quota project.
provider "google" {
  project               = var.gcp_project_id
  billing_project       = var.gcp_project_id
  user_project_override = true

  add_terraform_attribution_label = false
}
