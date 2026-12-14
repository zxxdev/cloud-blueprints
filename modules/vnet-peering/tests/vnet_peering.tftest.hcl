# Tests for the vnet-peering module. The azurerm provider is mocked: nothing reaches Azure and
# no credentials are needed. Run with: terraform test (from modules/vnet-peering).

mock_provider "azurerm" {}

variables {
  hub = {
    id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-hub-prod-weu"
    name                = "vnet-hub-prod-weu"
    resource_group_name = "rg-hub-prod-weu"
  }
  spoke = {
    id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-shop-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-shop-prod-weu"
    name                = "vnet-shop-prod-weu"
    resource_group_name = "rg-shop-prod-weu"
  }
}

run "hub_side_points_at_the_spoke" {
  command = plan

  assert {
    condition = (
      azurerm_virtual_network_peering.hub_to_spoke.virtual_network_name == var.hub.name &&
      azurerm_virtual_network_peering.hub_to_spoke.resource_group_name == var.hub.resource_group_name &&
      azurerm_virtual_network_peering.hub_to_spoke.remote_virtual_network_id == var.spoke.id
    )
    error_message = "The hub's half should live in the hub and point at the spoke."
  }
}

run "spoke_side_points_at_the_hub" {
  command = plan

  assert {
    condition = (
      azurerm_virtual_network_peering.spoke_to_hub.virtual_network_name == var.spoke.name &&
      azurerm_virtual_network_peering.spoke_to_hub.resource_group_name == var.spoke.resource_group_name &&
      azurerm_virtual_network_peering.spoke_to_hub.remote_virtual_network_id == var.hub.id
    )
    error_message = "The spoke's half should live in the spoke and point at the hub."
  }
}

run "names_say_where_each_half_goes" {
  command = plan

  assert {
    condition = (
      azurerm_virtual_network_peering.hub_to_spoke.name == "peer-vnet-hub-prod-weu-to-vnet-shop-prod-weu" &&
      azurerm_virtual_network_peering.spoke_to_hub.name == "peer-vnet-shop-prod-weu-to-vnet-hub-prod-weu"
    )
    error_message = "Each half should be called peer-<from>-to-<to>."
  }
}

run "both_halves_allow_traffic" {
  command = plan

  assert {
    condition = (
      azurerm_virtual_network_peering.hub_to_spoke.allow_virtual_network_access &&
      azurerm_virtual_network_peering.spoke_to_hub.allow_virtual_network_access
    )
    error_message = "Both halves should allow traffic between the networks."
  }

  assert {
    condition     = azurerm_virtual_network_peering.spoke_to_hub.allow_forwarded_traffic
    error_message = "The spoke should accept traffic forwarded by an appliance in the hub."
  }
}

run "gateway_is_off_on_both_sides_by_default" {
  command = plan

  assert {
    condition = (
      !azurerm_virtual_network_peering.hub_to_spoke.allow_gateway_transit &&
      !azurerm_virtual_network_peering.spoke_to_hub.use_remote_gateways
    )
    error_message = "Without a gateway in the hub, neither half should use one: Azure would refuse the peering."
  }
}

run "gateway_is_turned_on_on_both_sides_together" {
  command = plan

  variables {
    use_hub_gateway = true
  }

  assert {
    condition = (
      azurerm_virtual_network_peering.hub_to_spoke.allow_gateway_transit &&
      azurerm_virtual_network_peering.spoke_to_hub.use_remote_gateways
    )
    error_message = "The hub should lend its gateway and the spoke should use it."
  }
}

run "peering_a_network_with_itself_is_rejected" {
  command = plan

  variables {
    spoke = {
      id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-hub-prod-weu"
      name                = "vnet-hub-prod-weu"
      resource_group_name = "rg-hub-prod-weu"
    }
  }

  expect_failures = [var.spoke]
}
