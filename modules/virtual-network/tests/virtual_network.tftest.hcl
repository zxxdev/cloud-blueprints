# Tests for the virtual-network module. The azurerm provider is mocked: nothing reaches Azure and
# no credentials are needed. Run with: terraform test (from modules/virtual-network).

mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-shop-prod-weu"
  location            = "westeurope"
  name_suffix         = "shop-prod-weu"
  address_space       = "10.11.0.0/22"
  subnets = {
    app  = { address_prefix = "10.11.0.0/24" }
    data = { address_prefix = "10.11.1.0/24" }
  }
  tags = { workload = "shop" }
}

run "names_follow_the_convention" {
  command = plan

  assert {
    condition     = azurerm_virtual_network.this.name == "vnet-shop-prod-weu"
    error_message = "The network should be called vnet-<name_suffix>."
  }

  assert {
    condition     = azurerm_subnet.this["app"].name == "snet-app"
    error_message = "A subnet should be called snet-<short name>."
  }

  assert {
    condition     = azurerm_network_security_group.this["data"].name == "nsg-data-shop-prod-weu"
    error_message = "A security group should be called nsg-<subnet>-<name_suffix>."
  }
}

run "every_subnet_gets_its_own_security_group" {
  command = plan

  assert {
    condition     = keys(azurerm_subnet_network_security_group_association.this) == ["app", "data"]
    error_message = "Each subnet should be associated with a security group."
  }

  assert {
    condition = alltrue([
      for name in ["app", "data"] :
      azurerm_network_security_group.this[name].name == "nsg-${name}-shop-prod-weu"
    ])
    error_message = "Each subnet should have a security group of its own, not a shared one."
  }
}

run "security_group_also_filters_private_endpoints" {
  command = plan

  assert {
    condition     = alltrue([for subnet in azurerm_subnet.this : subnet.private_endpoint_network_policies == "Enabled"])
    error_message = "Private endpoints should be filtered by the subnet's security group and routes too."
  }
}

run "gateway_subnet_keeps_its_name_and_has_no_security_group" {
  command = plan

  variables {
    subnets = {
      GatewaySubnet = { address_prefix = "10.11.0.0/27" }
      shared        = { address_prefix = "10.11.1.0/24" }
    }
    routes = {
      default = { address_prefix = "0.0.0.0/0", next_hop_type = "VirtualAppliance", next_hop_in_ip_address = "10.11.1.4" }
    }
  }

  assert {
    condition     = azurerm_subnet.this["GatewaySubnet"].name == "GatewaySubnet"
    error_message = "Azure only accepts a VPN gateway in a subnet called exactly GatewaySubnet."
  }

  assert {
    condition     = keys(azurerm_subnet_network_security_group_association.this) == ["shared"]
    error_message = "GatewaySubnet must not get a security group."
  }

  assert {
    condition     = keys(azurerm_subnet_route_table_association.this) == ["shared"]
    error_message = "GatewaySubnet must not get the route table."
  }
}

run "subnets_have_no_default_way_out_to_the_internet" {
  command = plan

  assert {
    condition     = alltrue([for subnet in azurerm_subnet.this : subnet.default_outbound_access_enabled == false])
    error_message = "Subnets should not have Azure's implicit outbound access."
  }
}

run "no_route_table_without_routes" {
  command = plan

  assert {
    condition     = length(azurerm_route_table.this) == 0 && length(azurerm_subnet_route_table_association.this) == 0
    error_message = "With no routes there should be no route table."
  }
}

run "route_table_goes_on_every_subnet" {
  command = plan

  variables {
    routes = {
      default = { address_prefix = "0.0.0.0/0", next_hop_type = "VirtualAppliance", next_hop_in_ip_address = "10.10.1.4" }
    }
  }

  assert {
    condition     = azurerm_route_table.this[0].name == "rt-shop-prod-weu"
    error_message = "The route table should be called rt-<name_suffix>."
  }

  assert {
    condition     = keys(azurerm_subnet_route_table_association.this) == ["app", "data"]
    error_message = "Every subnet should use the route table."
  }
}

run "security_rules_are_passed_on" {
  command = plan

  variables {
    subnets = {
      app = {
        address_prefix = "10.11.0.0/24"
        security_rules = [{
          name                    = "allow-https-from-office"
          priority                = 100
          direction               = "Inbound"
          access                  = "Allow"
          protocol                = "Tcp"
          source_address_prefixes = ["192.168.10.0/24"]
          destination_port_ranges = ["443"]
        }]
      }
    }
  }

  assert {
    condition = anytrue([
      for rule in azurerm_network_security_group.this["app"].security_rule :
      rule.name == "allow-https-from-office" && rule.destination_port_range == "443" &&
      rule.source_address_prefix == "192.168.10.0/24"
    ])
    error_message = "The rule given for the subnet should be in its security group."
  }
}

run "subnet_outside_the_network_is_rejected" {
  command = plan

  variables {
    subnets = {
      app = { address_prefix = "10.11.4.0/24" }
    }
  }

  expect_failures = [azurerm_virtual_network.this]
}

run "overlapping_subnets_are_rejected" {
  command = plan

  variables {
    subnets = {
      app  = { address_prefix = "10.11.0.0/23" }
      data = { address_prefix = "10.11.1.0/24" }
    }
  }

  expect_failures = [azurerm_virtual_network.this]
}

run "range_not_written_as_its_network_is_rejected" {
  command = plan

  variables {
    address_space = "10.11.1.0/22"
  }

  expect_failures = [var.address_space]
}

run "public_address_space_is_rejected" {
  command = plan

  variables {
    address_space = "20.11.0.0/22"
    subnets = {
      app = { address_prefix = "20.11.0.0/24" }
    }
  }

  expect_failures = [var.address_space]
}

run "inbound_rule_from_the_internet_is_rejected" {
  command = plan

  variables {
    subnets = {
      app = {
        address_prefix = "10.11.0.0/24"
        security_rules = [{
          name                    = "allow-https-from-anywhere"
          priority                = 100
          direction               = "Inbound"
          access                  = "Allow"
          protocol                = "Tcp"
          source_address_prefixes = ["Internet"]
          destination_port_ranges = ["443"]
        }]
      }
    }
  }

  expect_failures = [var.subnets]
}

run "appliance_route_without_an_address_is_rejected" {
  command = plan

  variables {
    routes = {
      default = { address_prefix = "0.0.0.0/0", next_hop_type = "VirtualAppliance" }
    }
  }

  expect_failures = [var.routes]
}

run "service_tag_in_a_list_is_rejected" {
  command = plan

  variables {
    subnets = {
      app = {
        address_prefix = "10.11.0.0/24"
        security_rules = [{
          name                    = "allow-https"
          priority                = 100
          direction               = "Inbound"
          access                  = "Allow"
          protocol                = "Tcp"
          source_address_prefixes = ["VirtualNetwork", "192.168.10.0/24"]
          destination_port_ranges = ["443"]
        }]
      }
    }
  }

  expect_failures = [var.subnets]
}

run "two_rules_with_one_priority_are_rejected" {
  command = plan

  variables {
    subnets = {
      app = {
        address_prefix = "10.11.0.0/24"
        security_rules = [
          {
            name                    = "allow-https"
            priority                = 100
            direction               = "Inbound"
            access                  = "Allow"
            protocol                = "Tcp"
            source_address_prefixes = ["192.168.10.0/24"]
            destination_port_ranges = ["443"]
          },
          {
            name                    = "allow-ssh"
            priority                = 100
            direction               = "Inbound"
            access                  = "Allow"
            protocol                = "Tcp"
            source_address_prefixes = ["192.168.10.0/24"]
            destination_port_ranges = ["22"]
          },
        ]
      }
    }
  }

  expect_failures = [var.subnets]
}

run "subnet_smaller_than_a_29_is_rejected" {
  command = plan

  variables {
    subnets = {
      app = { address_prefix = "10.11.0.0/30" }
    }
  }

  expect_failures = [var.subnets]
}
