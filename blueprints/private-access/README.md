# Private access to storage and a database

Part of [cloud-blueprints](../../README.md).

A storage account and a PostgreSQL database that the internet cannot reach. Each one gets a
private endpoint: an address inside the workload's network. A private DNS zone makes the
services' usual names resolve to that address from inside the network.

```mermaid
flowchart LR
  accTitle: Private access blueprint
  accDescr: The orders network has an app subnet and an endpoints subnet. The endpoints subnet holds two private endpoints, one for the storage account's blobs and one for the PostgreSQL server. Both services have public access turned off. Two private DNS zones, linked to the network, make the services' names resolve to the endpoints. The internet has no way in.
  zones["Private DNS zones<br/>privatelink.blob.core.windows.net<br/>privatelink.postgres.database.azure.com"]
  subgraph vnet["vnet-orders-prod-weu<br/>10.13.0.0/22"]
    app["snet-app<br/>10.13.0.0/24"]
    subgraph endpoints["snet-endpoints<br/>10.13.1.0/24"]
      pepblob["pep-blob"]
      peppsql["pep-psql"]
    end
  end
  subgraph services["public access: off"]
    storage[("Storage account")]
    psql[("PostgreSQL")]
  end
  internet["Internet"]
  app -- "HTTPS 443" --> pepblob
  app -- "PostgreSQL 5432" --> peppsql
  pepblob --> storage
  peppsql --> psql
  zones -- "linked: names resolve<br/>to the endpoints" --- vnet
  services x-. "no way in" .- internet
  classDef outside stroke-dasharray:5 5
  class internet outside
```

Dashed: not built by this blueprint (the internet). The × marks the traffic the services refuse.

## What it creates

With the values in [network.auto.tfvars](network.auto.tfvars) and
[database.auto.tfvars](database.auto.tfvars):

| Resource | Names | Why |
| --- | --- | --- |
| Resource group | `rg-orders-prod-weu` | Everything of the workload together, with one owner. |
| Virtual network | `vnet-orders-prod-weu`, `10.13.0.0/22` | The next free range in the [hub-and-spoke](../hub-spoke) address plan, so it can join it as a spoke. |
| Subnets | `snet-app`, `snet-endpoints` | The endpoints get a subnet of their own, with its own security rules. |
| Storage account | `stordersprodweu<4 characters>` | Public access off, no sign-in with the account keys, no anonymous reads. |
| PostgreSQL flexible server | `psql-orders-prod-weu-<4 characters>` | Public access off, Entra ID sign-in only, no administrator password. |
| Private endpoints | `pep-blob-orders-prod-weu`, `pep-psql-orders-prod-weu` | One address in `snet-endpoints` for each service. |
| Private DNS zones | `privatelink.blob.core.windows.net`, `privatelink.postgres.database.azure.com` | Linked to the network; each endpoint writes its address in its zone. |

Storage account and server names are taken across all of Azure, so both end in four characters
worked out from the subscription and the resource group. They stay the same on every plan.

The security rules of the example: `snet-endpoints` accepts HTTPS and PostgreSQL from `snet-app`
only, and denies the rest of the virtual network. The rules also apply to the private endpoints,
because the [virtual-network](../../modules/virtual-network) module turns on network policies
for private endpoints, which Azure leaves off by default. The deny rule covers peered networks
too: a hub in `linked_networks` resolves the names, but its machines only connect once a rule
allows the hub's range.

## Rules it enforces

| Rule | How | Test |
| --- | --- | --- |
| Nothing is reachable from the internet | Public access off on both services, and a precondition on the `public_network_access` output that stops the plan if either is on | `nothing_is_reachable_from_the_internet` |
| Every service has a private endpoint in the endpoint subnet | The [private-endpoint](../../modules/private-endpoint) module, one per service | `every_service_has_a_private_endpoint` |
| Every endpoint writes its address in its own zone | The endpoint's DNS zone group | `every_endpoint_writes_in_its_own_zone` |
| The network that uses the endpoints is linked to the zones | The [private-dns-zone](../../modules/private-dns-zone) module, with the workload's network always in `linked_networks` | `zones_are_linked_to_the_workload_network`<br>`zones_are_also_linked_to_the_hub` |
| No password for the database | Entra ID sign-in only, with an Entra ID group as administrator | `database_takes_no_passwords` |
| The database logs who connects | Server log settings for connections, disconnections and checkpoints, and connection throttling | `database_log_settings_are_on` |

The tests are in [tests/private_access.tftest.hcl](tests/private_access.tftest.hcl). Turning
public access on in the code stops the plan before anything is created (Terraform 1.17, from a
test run, trimmed):

```text
Error: Module output value precondition failed

Nothing in this blueprint may be reachable from the internet, but public
access is on for: storage.
```

## Why it is designed this way

- **Private endpoints, not service endpoints.** A service endpoint is free but leaves the
  service on its public address, open to anything its firewall rules let in. A private endpoint
  costs a little per hour and takes the service off the internet. Why, and when a service
  endpoint is enough, is in [ADR 0005](../../docs/adr/0005-private-endpoint-not-service-endpoint.md).
- **The DNS zone is half the job.** Without it, the service's name resolves to its public
  address, the app connects there and the service refuses it. It is the most common mistake
  with private endpoints, so the tests check that every endpoint writes in its zone and that
  the network is linked to it.
- **No sign-in with keys or passwords.** Nobody can sign in to the storage account with its
  account keys, and the database has no password: people and apps sign in with Entra ID and a
  role. The account keys still exist in Azure, and Terraform keeps them in its state, marked
  sensitive, so the state has to be protected all the same.
- **Deleting the data takes a deliberate change.** The storage account and the server have
  `prevent_destroy`: a plan that would delete them stops instead.

Two Trivy findings are accepted, with the reason, in [.trivyignore.yaml](../../.trivyignore.yaml):
the storage keeps three copies in one region (`storage_replication` takes `GRS` or `GZRS`), and
it logs nothing yet: its logs will go to Log Analytics once the web-app blueprint adds the
workspace. The database's log settings are on, but the logs stay on the server until then too.

## Zones in one place, once there are several workloads

An Azure network can be linked to only one zone of each name. With one workload, its zones can
live with it, as here. With several workloads behind the same hub, each zone has to be created
once, in the hub, and linked to every spoke; a second `privatelink.blob.core.windows.net` linked
to the hub would be refused. The office needs the hub too: it cannot query Azure's private DNS
directly, so it asks DNS forwarders in the hub (the office-connection blueprint).

## What the tests do not prove

The tests run against a mocked provider ([ADR 0002](../../docs/adr/0002-validate-without-deploying.md)).
They prove the plan Terraform would send, not what Azure does with it: that a name resolves to
the endpoint, that the endpoint connects, or that the names are still free. Whoever applies it
may need to run Terraform from a machine that reaches the endpoints: with public access off,
Azure refuses calls to the storage account's data from outside.

## Using it

```bash
cd blueprints/private-access
terraform init
terraform test        # no account needed
terraform plan        # needs an Azure sign-in and ARM_SUBSCRIPTION_ID
```

To use your own values, change the two `.auto.tfvars` files in your copy, or pass a file of
your own with `-var-file=<file>`, whose values win over them. `database_admin` needs the object
ID of a real Entra ID group. The monthly cost estimate comes in a later version.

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

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| network | ../../modules/virtual-network | n/a |
| private\_dns\_zones | ../../modules/private-dns-zone | n/a |
| private\_endpoints | ../../modules/private-endpoint | n/a |
| resource\_group | ../../modules/resource-group | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_postgresql_flexible_server.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/postgresql_flexible_server) | resource |
| [azurerm_postgresql_flexible_server_active_directory_administrator.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/postgresql_flexible_server_active_directory_administrator) | resource |
| [azurerm_postgresql_flexible_server_configuration.logs](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/postgresql_flexible_server_configuration) | resource |
| [azurerm_storage_account.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_account) | resource |
| [azurerm_client_config.current](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| database\_admin | The Microsoft Entra group (or user, or service principal) that administers the database. The server takes no passwords: people and the app sign in with Entra ID, so there is no password to keep in the code, the state or a vault.<br/>`object_id` is the group's object ID in Entra ID; `principal_name` its display name. | <pre>object({<br/>    object_id      = string<br/>    principal_name = string<br/>    principal_type = optional(string, "Group")<br/>  })</pre> | n/a | yes |
| network | The workload's network: its range and its subnets, in the form of the virtual-network module. One subnet holds the private endpoints (see `endpoint_subnet`); its security rules decide who reaches the storage and the database.<br/>To add the workload to the hub-and-spoke blueprint, pick a range that is free in its address plan and peer the network with the hub. | <pre>object({<br/>    address_space = string<br/>    subnets = map(object({<br/>      address_prefix = string<br/>      security_rules = optional(list(object({<br/>        name                       = string<br/>        priority                   = number<br/>        direction                  = string<br/>        access                     = string<br/>        protocol                   = string<br/>        source_address_prefixes    = list(string)<br/>        destination_port_ranges    = list(string)<br/>        destination_address_prefix = optional(string, "*")<br/>        description                = optional(string)<br/>      })), [])<br/>    }))<br/>  })</pre> | n/a | yes |
| endpoint\_subnet | The subnet of `network` that holds the private endpoints, by its short name. | `string` | `"endpoints"` | no |
| environment | Environment of the workload: `dev`, `test` or `prod`. | `string` | `"prod"` | no |
| linked\_networks | Other networks that must reach the storage and the database by name, by a short name: usually the hub, whose DNS forwarders answer for the office. The workload's own network is always linked.<br/>An Azure network can be linked to only one zone of each name. With several workloads behind the same hub, the zones belong in the hub instead, created once (see the blueprint's README). | `map(string)` | `{}` | no |
| location | Azure region for every resource. Only the European regions of the resource-group module are allowed. | `string` | `"westeurope"` | no |
| owner | Team accountable for the workload, for the `owner` tag. | `string` | `"orders-team"` | no |
| storage\_replication | How the storage account keeps copies of the data: `LRS` (three copies in one datacentre, the cheapest), `ZRS` (across the region's zones), `GRS` or `GZRS` (also in a second region). | `string` | `"LRS"` | no |
| tags | Extra tags for every resource, such as `cost-center`. | `map(string)` | `{}` | no |
| workload | Name of the workload that owns the storage and the database, for every name and the `workload` tag. | `string` | `"orders"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| database | The PostgreSQL server: its ID, name and host name. The host name resolves to the private endpoint from the linked networks. |
| network | The workload's network: its ID, name, resource group and subnet IDs, to peer it with a hub. |
| private\_dns\_zones | Each private DNS zone, by service: its ID, name and the networks linked to it. |
| private\_endpoints | Each private endpoint, by service (`blob`, `psql`): its name, the subnet it is in, what it reaches and the DNS zones it writes in. |
| public\_network\_access | Whether the storage account and the database answer from the internet: `Disabled` for both, or the plan stops. |
| storage\_account | The storage account: its ID and name. Apps reach it as `<name>.blob.core.windows.net`, which resolves to the private endpoint from the linked networks. |
<!-- END_TF_DOCS -->
