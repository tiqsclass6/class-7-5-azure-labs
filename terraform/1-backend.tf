# Local state. It is excluded by .gitignore because it holds the account ID.
terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}
