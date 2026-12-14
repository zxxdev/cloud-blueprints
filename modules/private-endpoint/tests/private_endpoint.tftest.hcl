# Tests for the private-endpoint module. The azurerm provider is mocked: nothing reaches Azure
# and no credentials are needed. Run with: terraform test (from modules/private-endpoint).

mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-orders-prod-weu"
  location            = "westeurope"
  name_suffix         = "orders-prod-weu"
  service             = "blob"
  subnet_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-orders-prod-weu/subnets/snet-endpoints"
  resource_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Storage/storageAccounts/stordersprodweu1a2b"
  subresource         = "blob"
  private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
}

run "endpoint_reaches_the_service_from_the_subnet" {
  command = plan

  assert {
    condition     = output.name == "pep-blob-orders-prod-weu" && azurerm_private_endpoint.this.custom_network_interface_name == "nic-pep-blob-orders-prod-weu"
    error_message = "The endpoint and its network card should follow the naming convention."
  }

  assert {
    condition = (
      output.subnet_id == var.subnet_id &&
      output.resource_id == var.resource_id &&
      output.subresource == "blob"
    )
    error_message = "The endpoint should take its address from the given subnet and reach the given part of the service."
  }

  assert {
    condition     = one(azurerm_private_endpoint.this.private_service_connection).is_manual_connection == false
    error_message = "The connection should be approved straight away, as both sides belong to the same team."
  }
}

run "endpoint_registers_in_the_private_dns_zone" {
  command = plan

  assert {
    condition     = one(output.private_dns_zone_ids) == var.private_dns_zone_id
    error_message = "The endpoint should write its address in the given private DNS zone, or the service's name keeps resolving to its public address."
  }
}

run "zone_that_is_not_privatelink_is_rejected" {
  command = plan

  variables {
    private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/privateDnsZones/orders.example"
  }

  expect_failures = [var.private_dns_zone_id]
}

run "network_instead_of_subnet_is_rejected" {
  command = plan

  variables {
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-orders-prod-weu"
  }

  expect_failures = [var.subnet_id]
}
