# virtual-network

Part of [cloud-blueprints](../../README.md).

Creates one Azure virtual network with its subnets, a network security group for each subnet
and, when routes are given, a route table for them. It refuses an address plan with mistakes
before anything is created.

```hcl
module "network" {
  source = "../../modules/virtual-network"

  resource_group_name = module.rg.name
  location            = module.rg.location
  name_suffix         = module.rg.name_suffix # shop-prod-weu
  address_space       = "10.11.0.0/22"
  subnets = {
    app  = { address_prefix = "10.11.0.0/24" }
    data = { address_prefix = "10.11.1.0/24" }
  }
  tags = module.rg.tags
}
# vnet-shop-prod-weu, with snet-app and snet-data,
# and nsg-app-shop-prod-weu and nsg-data-shop-prod-weu on them
```

## Rules it enforces

| Rule | How | Test |
| --- | --- | --- |
| Every range is written as its network address | Validation: `10.11.1.0/22` is refused, it means `10.11.0.0/22` | `range_not_written_as_its_network_is_rejected` |
| The network uses private addresses | Validation against 10.0.0.0/8, 172.16.0.0/12 and 192.168.0.0/16 | `public_address_space_is_rejected` |
| Subnets are inside the network and do not overlap | Validation on `subnets`, naming the subnets at fault | `subnet_outside_the_network_is_rejected`<br>`overlapping_subnets_are_rejected` |
| Every subnet has its own security group | Created by the module, one per subnet; not on `GatewaySubnet` and the other subnets Azure manages | `every_subnet_gets_its_own_security_group`<br>`gateway_subnet_keeps_its_name_and_has_no_security_group` |
| No rule lets the whole internet in | Validation: no inbound `Allow` from `*`, `0.0.0.0/0`, `Internet` or `Any` | `inbound_rule_from_the_internet_is_rejected` |
| No implicit way out to the internet | `default_outbound_access_enabled = false` on every subnet the module creates | `subnets_have_no_default_way_out_to_the_internet` |
| Private endpoints are filtered like the rest of the subnet | Network policies for private endpoints on in every subnet the module creates (Azure leaves them off) | `security_group_also_filters_private_endpoints` |
| A route to an appliance says where the appliance is | Validation on `routes` | `appliance_route_without_an_address_is_rejected` |

The tests are in [tests/virtual_network.tftest.hcl](tests/virtual_network.tftest.hcl). They run
against a mocked provider, so they check the module's logic, not that Azure accepts the result.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11, < 2.0 |
| azurerm | >= 5.0, < 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| azurerm | >= 5.0, < 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_network_security_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_security_group) | resource |
| [azurerm_route_table.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/route_table) | resource |
| [azurerm_subnet.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet) | resource |
| [azurerm_subnet_network_security_group_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_network_security_group_association) | resource |
| [azurerm_subnet_route_table_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_route_table_association) | resource |
| [azurerm_virtual_network.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| address\_space | Address range of the network, in CIDR notation, such as `10.11.0.0/22`. It must be private (RFC 1918) and written as the network address. | `string` | n/a | yes |
| location | Azure region, the same as the resource group's. | `string` | n/a | yes |
| name\_suffix | End of every name: `<workload>-<environment>-<region code>`, as the `name_suffix` output of the resource-group module gives it. The network is called `vnet-<name_suffix>`. | `string` | n/a | yes |
| resource\_group\_name | Resource group for the network and everything the module creates with it, such as the `name` output of the resource-group module. | `string` | n/a | yes |
| subnets | Subnets, by short name. Each one gets the network security group `nsg-<name>-<name_suffix>`, with the rules given here on top of Azure's defaults, and is called `snet-<name>`. The subnets Azure manages itself (`GatewaySubnet`, `AzureFirewallSubnet`, `AzureFirewallManagementSubnet` and `RouteServerSubnet`) keep their exact name and take no security group or route table.<br/>Every range must be inside `address_space`, and no two may overlap. A rule cannot let in traffic from the whole internet. | <pre>map(object({<br/>    address_prefix = string<br/>    security_rules = optional(list(object({<br/>      name                       = string<br/>      priority                   = number<br/>      direction                  = string<br/>      access                     = string<br/>      protocol                   = string<br/>      source_address_prefixes    = list(string)<br/>      destination_port_ranges    = list(string)<br/>      destination_address_prefix = optional(string, "*")<br/>      description                = optional(string)<br/>    })), [])<br/>  }))</pre> | n/a | yes |
| routes | Routes for a route table attached to every subnet except the ones Azure manages. Empty: no route table, and Azure's system routes apply. `next_hop_in_ip_address` is needed, and only allowed, with `VirtualAppliance`. | <pre>map(object({<br/>    address_prefix         = string<br/>    next_hop_type          = string<br/>    next_hop_in_ip_address = optional(string)<br/>  }))</pre> | `{}` | no |
| tags | Tags for every resource the module creates, such as the `tags` output of the resource-group module. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| address\_space | Address range of the network. |
| id | Resource ID of the virtual network. |
| name | Name of the virtual network, such as `vnet-shop-prod-weu`. |
| network\_security\_group\_ids | Resource ID of the security group of each subnet that has one, by short name. |
| resource\_group\_name | Resource group the network is in. |
| route\_table\_id | Resource ID of the route table, or null when `routes` is empty. |
| routes | The routes in the route table, by name, as Terraform will set them; empty without a route table. |
| subnet\_address\_prefixes | Address range of each subnet, by short name. |
| subnet\_ids | Resource ID of each subnet, by the short name given in `subnets`. |
<!-- END_TF_DOCS -->
