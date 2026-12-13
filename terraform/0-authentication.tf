terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

# allowed_account_ids stops the run if the AWS login is for a different account.
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.expected_account_id]
}
