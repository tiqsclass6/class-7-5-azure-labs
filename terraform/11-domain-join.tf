# Gate 02: join BALBANK-APP01 to the directory. This is the same aws:domainJoin action that
# AWS-JoinDirectoryServiceDomain runs. That document takes the DNS addresses as a list, but an
# association's parameters are single strings, so the values are set here.
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_document
resource "aws_ssm_document" "domain_join" {
  name            = "${var.project}-domain-join"
  document_type   = "Command"
  document_format = "JSON"

  content = jsonencode({
    schemaVersion = "2.2"
    description   = "Join BALBANK-APP01 to ${var.directory_name}"
    mainSteps = [{
      action = "aws:domainJoin"
      name   = "domainJoin"
      inputs = {
        directoryId    = aws_directory_service_directory.corp.id
        directoryName  = aws_directory_service_directory.corp.name
        dnsIpAddresses = sort(aws_directory_service_directory.corp.dns_ip_addresses)
      }
    }]
  })
}

# The instance restarts during the join. Terraform waits up to 30 minutes for success.
resource "aws_ssm_association" "domain_join" {
  association_name                 = "${var.project}-domain-join"
  name                             = aws_ssm_document.domain_join.name
  wait_for_success_timeout_seconds = 1800

  targets {
    key    = "InstanceIds"
    values = [aws_instance.app.id]
  }
}
