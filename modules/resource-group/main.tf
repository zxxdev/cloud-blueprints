locals {
  # The regions this repository allows, all in Europe, and the short code each one takes in
  # names. Azure has no official list of codes: these are this repository's own.
  region_codes = {
    francecentral      = "frc"
    germanywestcentral = "gwc"
    northeurope        = "neu"
    spaincentral       = "spc"
    swedencentral      = "sdc"
    westeurope         = "weu"
  }

  # rg-<workload>-<environment>-<region code>, as in the Cloud Adoption Framework's naming
  # guidance: the resource type first, then the workload, the environment and the region. No
  # instance number: one resource group per workload, environment and region.
  # The other modules put their own type in front of the same suffix: vnet-shop-prod-weu.
  name_suffix = "${var.workload}-${var.environment}-${local.region_codes[var.location]}"
  name        = "rg-${local.name_suffix}"

  # Set by the module, so every resource group can be traced to a workload, an environment and a
  # team, and anything created by hand stands out by not carrying managed-by.
  required_tags = {
    workload    = var.workload
    environment = var.environment
    owner       = var.owner
    managed-by  = "terraform"
  }
}

resource "azurerm_resource_group" "this" {
  name     = local.name
  location = var.location
  tags     = merge(var.tags, local.required_tags)
}
