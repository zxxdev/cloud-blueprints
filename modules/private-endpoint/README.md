# private-endpoint

Part of [cloud-blueprints](../../README.md).

Gives a service, such as a storage account or a database, a private address in a subnet, and
writes that address in the service's private DNS zone. With the service's public access off,
the endpoint is the only way in.

```hcl
module "blob_endpoint" {
  source = "../../modules/private-endpoint"

  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  name_suffix         = module.resource_group.name_suffix
  service             = "blob"
  subnet_id           = module.network.subnet_ids["endpoints"]
  resource_id         = azurerm_storage_account.this.id
  subresource         = "blob"
  private_dns_zone_id = module.blob_zone.id
  tags                = module.resource_group.tags
}
# pep-blob-orders-prod-weu, with its network card nic-pep-blob-orders-prod-weu
```

`subresource` is the part of the service the endpoint reaches, as Azure names it: a storage
account needs one endpoint for blobs, another for files, and so on. The DNS zone comes from the
[private-dns-zone](../private-dns-zone) module.

## Rules it enforces

| Rule | How | Test |
| --- | --- | --- |
| The endpoint is in the given subnet and reaches the given service | Set from the inputs, approved straight away | `endpoint_reaches_the_service_from_the_subnet` |
| Every endpoint writes its address in a private DNS zone | `private_dns_zone_id` is required and must be a `privatelink.` zone | `endpoint_registers_in_the_private_dns_zone`<br>`zone_that_is_not_privatelink_is_rejected` |
| The endpoint goes in a subnet, not a network | Validation on `subnet_id` | `network_instead_of_subnet_is_rejected` |

The tests are in [tests/private_endpoint.tftest.hcl](tests/private_endpoint.tftest.hcl). They run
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
| [azurerm_private_endpoint.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| location | Azure region of the private endpoint: the region of its network. | `string` | n/a | yes |
| name\_suffix | The `name_suffix` output of the resource-group module, such as `orders-prod-weu`. The endpoint is named `pep-<service>-<name_suffix>`. | `string` | n/a | yes |
| private\_dns\_zone\_id | Resource ID of the private DNS zone the endpoint writes its address in, from the private-dns-zone module. Without it, the service's name keeps resolving to its public address. | `string` | n/a | yes |
| resource\_group\_name | Resource group for the private endpoint, usually the workload's. | `string` | n/a | yes |
| resource\_id | Resource ID of the service the endpoint reaches, such as a storage account or a PostgreSQL server. | `string` | n/a | yes |
| service | Short name of the service behind the endpoint, for the endpoint's name, such as `blob` or `psql`. | `string` | n/a | yes |
| subnet\_id | Subnet the endpoint takes its private address from. | `string` | n/a | yes |
| subresource | Which part of the service the endpoint reaches, as Azure names it: `blob` for a storage account's blobs, `postgresqlServer` for a PostgreSQL flexible server. | `string` | n/a | yes |
| tags | Tags for the endpoint, usually the `tags` output of the resource-group module. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| id | Resource ID of the private endpoint. |
| name | Name of the private endpoint, such as `pep-blob-orders-prod-weu`. |
| private\_dns\_zone\_ids | The private DNS zones the endpoint writes its address in. |
| resource\_id | Resource ID of the service the endpoint reaches. |
| subnet\_id | Subnet the endpoint takes its address from. |
| subresource | The part of the service the endpoint reaches, such as `blob`. |
<!-- END_TF_DOCS -->
