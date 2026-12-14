resource "azurerm_private_dns_zone" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# A link lets a network's machines use the zone. Without it, the network's DNS answers the
# service's public address and traffic goes the public way, which a service with public access
# turned off then refuses.
resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = var.linked_networks

  name                = "link-${each.key}"
  private_dns_zone_id = azurerm_private_dns_zone.this.id
  virtual_network_id  = each.value

  # The records are written by each private endpoint, not by the machines of the network.
  registration_enabled = false
  tags                 = var.tags
}
