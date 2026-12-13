# State: gs://class-7-5-assignments/cross-cloud-iam-identity/identity.tfstate
# GCS names the file after the workspace, so this folder uses the workspace "identity".
# https://developer.hashicorp.com/terraform/language/backend/gcs
terraform {
  backend "gcs" {
    bucket = "class-7-5-assignments"
    prefix = "cross-cloud-iam-identity"
  }
}
