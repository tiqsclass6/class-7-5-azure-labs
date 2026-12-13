output "region" {
  description = "Region the lab was built in. Used by scripts/post_apply.sh."
  value       = var.region
}

output "directory_id" {
  description = "AWS Managed Microsoft AD directory ID. Used by scripts/post_apply.sh."
  value       = aws_directory_service_directory.corp.id
}

output "lab" {
  description = "IDs for the gate documents."

  value = {
    vpc_id              = aws_vpc.lab.id
    nat_gateway_id      = aws_nat_gateway.lab.id
    directory_dns       = sort(aws_directory_service_directory.corp.dns_ip_addresses)
    balbank_app01       = aws_instance.app.id
    balbank_app01_ip    = aws_instance.app.private_ip
    not_balerica_test01 = aws_instance.control.id
  }
}

output "next_steps" {
  description = "What to run after apply."
  value       = "Run: bash scripts/post_apply.sh   Then follow terraform/README.md from step 4."
}
