# The AWS provider stores the directory password in state. To keep the real one out, the directory
# starts with this throwaway password, and scripts/post_apply.sh replaces it with the password
# in Secrets Manager.
resource "random_password" "initial_admin" {
  length           = 32
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "!#%+-_="
}

# Gate 01. Creation takes about 35 minutes.
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/directory_service_directory
resource "aws_directory_service_directory" "corp" {
  name        = var.directory_name
  short_name  = var.directory_short_name
  description = "SEIR Foundations Balerica Bank Managed AD"
  type        = "MicrosoftAD"
  edition     = "Standard"
  password    = random_password.initial_admin.result

  vpc_settings {
    vpc_id     = aws_vpc.lab.id
    subnet_ids = [aws_subnet.lab["private1-a"].id, aws_subnet.lab["private1-b"].id]
  }

  timeouts {
    create = "90m"
    delete = "60m"
  }
}
