locals {
  name = "pep-${var.service}-${var.name_suffix}"
}

resource "azurerm_private_endpoint" "this" {
  name                = local.name
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.subnet_id

  # Azure names the endpoint's network card after a random suffix unless told otherwise.
  custom_network_interface_name = "nic-${local.name}"

  private_service_connection {
    name                           = local.name
    private_connection_resource_id = var.resource_id
    subresource_names              = [var.subresource]
    # Same team owns both sides, so the connection is approved straight away.
    is_manual_connection = false
  }

  # The endpoint writes its private address in the zone, and keeps it there if the address changes.
  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }

  tags = var.tags
}
