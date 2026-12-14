terraform {
  # 1.9: validations that read other variables and locals. 1.11: terraform test -junit-xml.
  required_version = ">= 1.11, < 2.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0, < 6.0"
    }
  }
}

# Nothing in this repository is applied (docs/adr/0002). Whoever deploys a copy sets the
# subscription with ARM_SUBSCRIPTION_ID and signs in as usual.
provider "azurerm" {
  features {}

  # The storage account takes no account keys (shared_access_key_enabled = false), so Terraform
  # signs in to it with Entra ID too.
  storage_use_azuread = true
}
