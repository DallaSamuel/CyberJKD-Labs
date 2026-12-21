variable "resource_group_name" {
  description = "Lab 1 resource group. Must match exactly."
  type        = string
  default     = "rg-vmharden-lab"
}

variable "vm_name" {
  description = "Lab 1 VM. Must match exactly."
  type        = string
  default     = "vm-harden01"
}

# No defaults on purpose: Terraform stops if these are missing,
# so a role can never land on a placeholder identity.
variable "sysadmin_object_id" {
  description = "Entra Object ID for SysAdmin. Gets Owner on vm-harden01."
  type        = string
}

variable "support_user_object_id" {
  description = "Entra Object ID for SupportTech. Gets Virtual Machine Contributor on vm-harden01."
  type        = string
}

variable "auditor_object_id" {
  description = "Entra Object ID for Auditor. Gets Reader on vm-harden01."
  type        = string
}
