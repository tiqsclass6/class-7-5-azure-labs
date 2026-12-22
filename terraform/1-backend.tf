# State: gs://class-7-5-assignments/cross-cloud-iam-entra-id-user-deployment/default.tfstate
# The state holds the generated password and the tenant, account, and organization IDs.
# The bucket is private and keeps older versions; never make it public.
# https://developer.hashicorp.com/terraform/language/backend/gcs
terraform {
  backend "gcs" {
    bucket = "class-7-5-assignments"
    prefix = "cross-cloud-iam-entra-id-user-deployment"
  }
}
