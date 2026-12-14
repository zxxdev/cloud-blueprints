# Tests for the private-dns-zone module. The azurerm provider is mocked: nothing reaches Azure
# and no credentials are needed. Run with: terraform test (from modules/private-dns-zone).

mock_provider "azurerm" {
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net" }
  }
}

variables {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = "rg-orders-prod-weu"
  linked_networks = {
    orders = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-orders-prod-weu"
    hub    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-hub-prod-weu"
  }
}

run "every_network_is_linked_to_the_zone" {
  command = apply

  assert {
    condition     = tomap(output.linked_network_ids) == var.linked_networks
    error_message = "Each network in linked_networks should get a link to the zone, and no other network."
  }

  assert {
    condition = alltrue([
      for link in azurerm_private_dns_zone_virtual_network_link.this :
      link.private_dns_zone_id == azurerm_private_dns_zone.this.id
    ])
    error_message = "Every link should belong to this zone."
  }

  assert {
    condition     = azurerm_private_dns_zone_virtual_network_link.this["hub"].name == "link-hub"
    error_message = "A link should be named after the network it links."
  }
}

run "machines_do_not_register_in_the_zone" {
  command = plan

  assert {
    condition     = alltrue([for link in azurerm_private_dns_zone_virtual_network_link.this : link.registration_enabled == false])
    error_message = "Only private endpoints should write records in the zone, not every machine of the linked networks."
  }
}

run "zone_that_is_not_privatelink_is_rejected" {
  command = plan

  variables {
    name = "blob.core.windows.net"
  }

  expect_failures = [var.name]
}

run "zone_without_networks_is_rejected" {
  command = plan

  variables {
    linked_networks = {}
  }

  expect_failures = [var.linked_networks]
}

run "link_to_something_that_is_not_a_network_is_rejected" {
  command = plan

  variables {
    linked_networks = {
      orders = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-orders-prod-weu/subnets/snet-app"
    }
  }

  expect_failures = [var.linked_networks]
}
