# resource-group

Part of [cloud-blueprints](../../README.md).

Creates one Azure resource group with a name built from its inputs and the tags every resource
group in this repository must carry. The blueprints start from it.

```hcl
module "rg" {
  source = "../../modules/resource-group"

  workload    = "shop"
  environment = "prod"
  location    = "westeurope"
  owner       = "platform-team"
  tags        = { cost-center = "cc-1234" }
}
# name: rg-shop-prod-weu
# tags: workload, environment, owner, managed-by = terraform, cost-center
```

## Rules it enforces

| Rule | How | Test |
| --- | --- | --- |
| The name is `rg-<workload>-<environment>-<region code>` | Built by the module, not passed in | `name_follows_the_convention`<br>`region_code_comes_from_the_location`<br>`every_allowed_region_has_its_code` |
| Only the listed European regions | Validation on `location`, against an allow-list | `every_allowed_region_has_its_code`<br>`region_outside_europe_is_rejected`<br>`european_region_not_in_the_list_is_rejected` |
| Every resource group says what it is for, where it runs and who owns it | `workload`, `environment`, `owner` and `managed-by` tags, which the caller cannot replace | `required_tags_are_set`<br>`required_tag_cannot_be_overridden`<br>`managed_by_tag_cannot_be_overridden` |

The tests are in [tests/resource_group.tftest.hcl](tests/resource_group.tftest.hcl). They run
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
| [azurerm_resource_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| environment | Environment the resources belong to: `dev`, `test` or `prod`. Used in the name and in the `environment` tag. | `string` | n/a | yes |
| location | Azure region for the resource group. Only the European regions listed in `local.region_codes` are allowed. | `string` | n/a | yes |
| owner | Team accountable for the resources, such as `platform-team`. Goes in the `owner` tag. | `string` | n/a | yes |
| workload | Short name of what the resource group holds, such as `shop` or `hub`: 2 to 16 lowercase letters or digits, starting with a letter. Used in the name and in the `workload` tag. | `string` | n/a | yes |
| tags | Extra tags, such as `cost-center`. They cannot set the tags the module sets itself: `workload`, `environment`, `owner` and `managed-by`. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| id | Resource ID of the resource group. |
| location | Azure region of the resource group. |
| name | Name of the resource group, such as `rg-shop-prod-weu`. |
| name\_suffix | The name without its `rg-` prefix, such as `shop-prod-weu`, for the other resources of the workload: `vnet-shop-prod-weu`. |
| tags | All the tags on the resource group: the required ones and the extra ones. Resources in the group can take them as they are. |
<!-- END_TF_DOCS -->
