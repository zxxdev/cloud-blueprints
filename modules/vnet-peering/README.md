# vnet-peering

Part of [cloud-blueprints](../../README.md).

Peers a spoke network with the hub. A peering in Azure has two halves, one in each network,
and traffic only flows once both exist; this module always creates the two together.

```hcl
module "peering" {
  source = "../../modules/vnet-peering"

  hub = {
    id                  = module.hub.id
    name                = module.hub.name
    resource_group_name = module.hub.resource_group_name
  }
  spoke = {
    id                  = module.shop.id
    name                = module.shop.name
    resource_group_name = module.shop.resource_group_name
  }
}
# peer-vnet-hub-prod-weu-to-vnet-shop-prod-weu, in the hub
# peer-vnet-shop-prod-weu-to-vnet-hub-prod-weu, in the spoke
```

[Peering is not transitive](../../blueprints/hub-spoke/README.md): two spokes peered with the
same hub do not reach each other through it. For that, an appliance in the hub has to forward the
traffic, which is why the spoke's half accepts forwarded traffic. The spoke's half is created
after the hub's: Azure only lets a spoke use the hub's gateway once the hub's half allows it.

## Rules it enforces

| Rule | How | Test |
| --- | --- | --- |
| Every peering exists in both directions | Both halves come from the same module call | `hub_side_points_at_the_spoke`<br>`spoke_side_points_at_the_hub` |
| The gateway is shared on both sides or on neither | One input, `use_hub_gateway`, sets `allow_gateway_transit` in the hub and `use_remote_gateways` in the spoke | `gateway_is_off_on_both_sides_by_default`<br>`gateway_is_turned_on_on_both_sides_together` |
| A network is not peered with itself | Validation on `spoke` | `peering_a_network_with_itself_is_rejected` |

The tests are in [tests/vnet_peering.tftest.hcl](tests/vnet_peering.tftest.hcl). They run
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
| [azurerm_virtual_network_peering.hub_to_spoke](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network_peering) | resource |
| [azurerm_virtual_network_peering.spoke_to_hub](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network_peering) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| hub | The hub network: its resource ID, name and resource group, as the virtual-network module gives them. | <pre>object({<br/>    id                  = string<br/>    name                = string<br/>    resource_group_name = string<br/>  })</pre> | n/a | yes |
| spoke | The spoke network, in the same form as `hub`. | <pre>object({<br/>    id                  = string<br/>    name                = string<br/>    resource_group_name = string<br/>  })</pre> | n/a | yes |
| use\_hub\_gateway | Let the spoke use the VPN or ExpressRoute gateway in the hub to reach the office. Turn it on only once the hub has a gateway: Azure refuses the peering before that. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| hub\_to\_spoke | The half of the peering in the hub: its ID, the network it is in and the network it points to. |
| spoke\_to\_hub | The half of the peering in the spoke, in the same form as `hub_to_spoke`. |
<!-- END_TF_DOCS -->
