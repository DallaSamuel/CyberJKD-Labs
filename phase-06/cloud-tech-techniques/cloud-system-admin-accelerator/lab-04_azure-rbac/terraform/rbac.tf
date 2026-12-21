# Owner: full control of this one VM, including who else gets access to it.
# Production: split into Contributor + User Access Administrator, or use PIM.
resource "azurerm_role_assignment" "sysadmin_owner" {
  scope                = data.azurerm_virtual_machine.vm.id
  role_definition_name = "Owner"
  principal_id         = var.sysadmin_object_id
}

# Virtual Machine Contributor: start, stop, restart, run commands.
# NOTE: this role includes Microsoft.Compute/virtualMachines/*, so it CAN delete the VM.
# It cannot create or remove role assignments.
resource "azurerm_role_assignment" "supporttech_vm_contributor" {
  scope                = data.azurerm_virtual_machine.vm.id
  role_definition_name = "Virtual Machine Contributor"
  principal_id         = var.support_user_object_id
}

# Reader: view only. No actions of any kind.
resource "azurerm_role_assignment" "auditor_reader" {
  scope                = data.azurerm_virtual_machine.vm.id
  role_definition_name = "Reader"
  principal_id         = var.auditor_object_id
}
