# private-dns-zone

Part of [cloud-blueprints](../../README.md).

Creates a private DNS zone for a service's private endpoints and links it to the networks that
use them. Without the zone and the link, the service's name keeps resolving to its public
address, and a service with public access off refuses the connection.

```hcl
module "blob_zone" {
  source = "../../modules/private-dns-zone"

  name                = "privatelink.blob.core.windows.net"
  resource_group_name = module.resource_group.name
  linked_networks = {
    orders = module.network.id
    hub    = module.hub.id
  }
  tags = module.resource_group.tags
}
# link-orders and link-hub, with registration off
```

The zone's name is fixed by Azure for each service: `privatelink.blob.core.windows.net` for
blobs, `privatelink.postgres.database.azure.com` for PostgreSQL. The records are written by the
private endpoints, so the links do not let the machines of the network register themselves.

## Rules it enforces

| Rule | How | Test |
| --- | --- | --- |
| Every network in `linked_networks` is linked, and only those | One link per entry | `every_network_is_linked_to_the_zone` |
| Only private endpoints write in the zone | Registration off on every link | `machines_do_not_register_in_the_zone` |
| The zone is one Azure uses for private endpoints | Validation on `name`: a `privatelink.` zone | `zone_that_is_not_privatelink_is_rejected` |
| A zone is linked to at least one network, by its network ID | Validations on `linked_networks` | `zone_without_networks_is_rejected`<br>`link_to_something_that_is_not_a_network_is_rejected` |

The tests are in [tests/private_dns_zone.tftest.hcl](tests/private_dns_zone.tftest.hcl). They run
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
| [azurerm_private_dns_zone.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone) | resource |
| [azurerm_private_dns_zone_virtual_network_link.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone_virtual_network_link) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| linked\_networks | Networks whose machines resolve names through this zone, by a short name used in the link's name (such as `hub` or `orders`). Every network that reaches the private endpoints needs a link, or the service's name keeps resolving to its public address. | `map(string)` | n/a | yes |
| name | Name of the zone: the `privatelink.` zone Azure documents for the service, such as `privatelink.blob.core.windows.net`. Another name would not be used by Azure's DNS for the service's private endpoints. | `string` | n/a | yes |
| resource\_group\_name | Resource group for the zone, usually the one of the workload or of the hub. | `string` | n/a | yes |
| tags | Tags for the zone and its links, usually the `tags` output of the resource-group module. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| id | Resource ID of the zone, for the private endpoints that register in it. |
| linked\_network\_ids | Resource ID of each linked network, by the short name given in `linked_networks`. |
| name | Name of the zone. |
<!-- END_TF_DOCS -->
