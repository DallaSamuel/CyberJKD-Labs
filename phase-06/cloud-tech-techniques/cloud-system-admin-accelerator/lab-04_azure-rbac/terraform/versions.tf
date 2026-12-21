terraform {
  required_version = ">= 1.5.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }
  # State is kept locally for this lab (gitignored).
  # Lab 1 was built in the portal, so there is no remote state account to reuse.
}

provider "azurerm" {
  features {}
  # Only Compute + Authorization are used, and both were already registered.
  # Without this, azurerm 3.x tries to register ~70 providers on first plan.
  skip_provider_registration = true
}
