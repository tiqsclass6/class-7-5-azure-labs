# State: gs://class-7-5-assignments/cross-cloud-iam-identity/root.tfstate
# GCS names the file after the workspace, so this folder uses the workspace "root".
# https://developer.hashicorp.com/terraform/language/backend/gcs
terraform {
  backend "gcs" {
    bucket = "class-7-5-assignments"
    prefix = "cross-cloud-iam-identity"
  }
}
