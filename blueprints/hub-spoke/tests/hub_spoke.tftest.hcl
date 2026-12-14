# Tests for the hub-and-spoke blueprint, with the address plan of network.auto.tfvars unless a run
# says otherwise. The azurerm provider is mocked: nothing reaches Azure and no credentials are
# needed. Run with: terraform test (from blueprints/hub-spoke).

# The provider checks that the IDs it is given look like Azure IDs, so the mock returns made-up
# IDs of the right shape. Each network gets its own (override_resource below), so the tests can
# follow which network each peering points at.
mock_provider "azurerm" {
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/snet-test" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/networkSecurityGroups/nsg-test" }
  }
  mock_resource "azurerm_route_table" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/routeTables/rt-test" }
  }
}

override_resource {
  target = module.hub_network.azurerm_virtual_network.this
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-hub-prod-weu" }
}

override_resource {
  target = module.spoke_networks["shop"].azurerm_virtual_network.this
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-shop-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-shop-prod-weu" }
}

override_resource {
  target = module.spoke_networks["intranet"].azurerm_virtual_network.this
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-intranet-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-intranet-prod-weu" }
}

run "hub_and_two_spokes_each_in_its_resource_group" {
  command = plan

  assert {
    condition     = output.hub.name == "vnet-hub-prod-weu" && output.hub.resource_group_name == "rg-hub-prod-weu"
    error_message = "The hub should be vnet-hub-prod-weu in rg-hub-prod-weu."
  }

  assert {
    condition = (
      output.spokes["shop"].resource_group_name == "rg-shop-prod-weu" &&
      output.spokes["intranet"].resource_group_name == "rg-intranet-prod-weu"
    )
    error_message = "Each spoke should have its own resource group, named after its workload."
  }
}

run "every_spoke_is_peered_both_ways" {
  # apply, so the mocked networks have IDs to compare with.
  command = apply

  assert {
    condition = alltrue([
      for name, peering in output.peerings :
      peering.hub_to_spoke.virtual_network_name == output.hub.name &&
      peering.hub_to_spoke.remote_virtual_network_id == output.spokes[name].id
    ])
    error_message = "For every spoke, the hub should have a peering that points at that spoke."
  }

  assert {
    condition = alltrue([
      for name, peering in output.peerings :
      peering.spoke_to_hub.virtual_network_name == output.spokes[name].name &&
      peering.spoke_to_hub.remote_virtual_network_id == output.hub.id
    ])
    error_message = "Every spoke should have a peering that points back at the hub."
  }

  assert {
    condition     = keys(output.peerings) == keys(output.spokes)
    error_message = "Every spoke, and only the spokes, should be peered with the hub."
  }
}

run "no_route_tables_without_an_appliance" {
  command = plan

  assert {
    condition     = alltrue([for spoke in output.spokes : spoke.route_table_id == null])
    error_message = "With no appliance in the hub, the spokes should keep Azure's system routes."
  }
}

run "spokes_route_through_the_appliance" {
  command = apply

  variables {
    hub = {
      address_space = "10.10.0.0/22"
      subnets = {
        GatewaySubnet = { address_prefix = "10.10.0.0/27" }
        shared        = { address_prefix = "10.10.1.0/24" }
      }
      appliance_ip = "10.10.1.4"
    }
  }

  assert {
    condition     = alltrue([for spoke in output.spokes : spoke.route_table_id != null])
    error_message = "Every spoke should get a route table."
  }

  assert {
    condition = alltrue([
      for network in module.spoke_networks :
      network.routes == {
        default-via-hub = { address_prefix = "0.0.0.0/0", next_hop_type = "VirtualAppliance", next_hop_in_ip_address = "10.10.1.4" }
      }
    ])
    error_message = "Each spoke should send everything outside its network to the appliance, and have no other route."
  }

  assert {
    condition     = module.hub_network.route_table_id == null
    error_message = "The hub should not get the spokes' route table: the appliance lives there."
  }
}

run "overlapping_spokes_are_rejected" {
  command = plan

  variables {
    spokes = {
      shop     = { address_space = "10.11.0.0/22", subnets = { app = { address_prefix = "10.11.0.0/24" } } }
      intranet = { address_space = "10.11.2.0/23", subnets = { app = { address_prefix = "10.11.2.0/24" } } }
    }
  }

  expect_failures = [output.address_plan]
}

run "spoke_overlapping_the_hub_is_rejected" {
  command = plan

  variables {
    spokes = {
      shop = { address_space = "10.10.0.0/16", subnets = { app = { address_prefix = "10.10.8.0/24" } } }
    }
  }

  expect_failures = [output.address_plan]
}

run "spoke_overlapping_the_office_is_rejected" {
  command = plan

  variables {
    on_premises_ranges = ["10.12.0.0/16"]
  }

  expect_failures = [output.address_plan]
}

run "ranges_next_to_each_other_are_accepted" {
  command = plan

  variables {
    spokes = {
      shop     = { address_space = "10.11.0.0/22", subnets = { app = { address_prefix = "10.11.0.0/24" } } }
      intranet = { address_space = "10.11.4.0/22", subnets = { app = { address_prefix = "10.11.4.0/24" } } }
    }
  }

  assert {
    condition     = length(output.spokes) == 2
    error_message = "10.11.0.0/22 ends at 10.11.3.255, so 10.11.4.0/22 does not overlap it and must be accepted."
  }
}

run "appliance_outside_the_hub_is_rejected" {
  command = plan

  variables {
    hub = {
      address_space = "10.10.0.0/22"
      subnets       = { shared = { address_prefix = "10.10.1.0/24" } }
      appliance_ip  = "10.11.0.4"
    }
  }

  expect_failures = [var.hub]
}

run "spoke_called_hub_is_rejected" {
  command = plan

  variables {
    spokes = {
      hub = { address_space = "10.11.0.0/22", subnets = { app = { address_prefix = "10.11.0.0/24" } } }
    }
  }

  expect_failures = [var.spokes]
}

run "hub_overlapping_the_office_is_rejected" {
  command = plan

  variables {
    on_premises_ranges = ["10.10.0.0/24"]
  }

  expect_failures = [output.address_plan]
}

run "appliance_in_the_gateway_subnet_is_rejected" {
  command = plan

  variables {
    hub = {
      address_space = "10.10.0.0/22"
      subnets = {
        GatewaySubnet = { address_prefix = "10.10.0.0/27" }
        shared        = { address_prefix = "10.10.1.0/24" }
      }
      appliance_ip = "10.10.0.10"
    }
  }

  expect_failures = [var.hub]
}

run "appliance_on_an_address_azure_keeps_is_rejected" {
  command = plan

  variables {
    hub = {
      address_space = "10.10.0.0/22"
      subnets = {
        GatewaySubnet = { address_prefix = "10.10.0.0/27" }
        shared        = { address_prefix = "10.10.1.0/24" }
      }
      # 10.10.1.1 is the subnet's default gateway: Azure keeps .0 to .3 and the last address.
      appliance_ip = "10.10.1.1"
    }
  }

  expect_failures = [var.hub]
}
