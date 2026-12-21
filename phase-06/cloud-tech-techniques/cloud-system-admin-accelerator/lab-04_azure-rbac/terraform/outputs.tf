output "resource_group_name" { value = data.azurerm_resource_group.lab.name }
output "vm_name" { value = data.azurerm_virtual_machine.vm.name }

output "vm_id" {
  description = "Full resource ID. The scope all three assignments use."
  value       = data.azurerm_virtual_machine.vm.id
}

output "rbac_summary" {
  description = "View with: terraform output -json rbac_summary"
  sensitive   = true
  value = {
    owner       = azurerm_role_assignment.sysadmin_owner.id
    contributor = azurerm_role_assignment.supporttech_vm_contributor.id
    reader      = azurerm_role_assignment.auditor_reader.id
  }
}
