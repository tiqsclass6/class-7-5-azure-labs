# Separate state from the infrastructure, so destroying the billable lab never removes these connections.
terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}
