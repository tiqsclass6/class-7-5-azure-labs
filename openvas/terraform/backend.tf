# State is kept in the same private bucket as the main deployment, under its
# own prefix, so this stack can never change the Entra, AWS or Workforce
# Identity resources in ../../terraform.
terraform {
  backend "gcs" {
    bucket = "class-7-5-assignments"
    prefix = "cross-cloud-iam-entra-id-user-deployment-openvas"
  }
}
