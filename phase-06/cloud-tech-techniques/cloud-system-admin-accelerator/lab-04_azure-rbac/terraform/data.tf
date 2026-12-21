# Read Lab 1's resources. Data sources never create or change anything.
data "azurerm_resource_group" "lab" {
  name = var.resource_group_name
}

# Gives us the VM's full resource ID, which is the scope for every assignment.
# VM ID as scope   = role applies to vm-harden01 only.
# RG ID as scope   = role applies to the VNet, NSG, storage account and everything else.
data "azurerm_virtual_machine" "vm" {
  name                = var.vm_name
  resource_group_name = data.azurerm_resource_group.lab.name
}
