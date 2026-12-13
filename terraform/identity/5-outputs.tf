output "entra_group_object_ids" {
  description = "Object IDs of the Balerica access groups."
  value       = { for name, group in azuread_group.access : name => group.object_id }
}

output "operator_permission_set_arn" {
  description = "ARN of BalericaBank-Operator, once it is created."
  value       = one(aws_ssoadmin_permission_set.operator[*].arn)
}
