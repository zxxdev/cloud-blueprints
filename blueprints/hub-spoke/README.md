# Hub-and-spoke network

Part of [cloud-blueprints](../../README.md).

A central network (the hub) for what is shared, and one network per workload (the spokes),
each peered with the hub. Each workload is isolated from the others, and what they share, such
as the way to the office, is set up and paid for once.

```mermaid
flowchart LR
  accTitle: Hub-and-spoke network of this blueprint
  accDescr: The office will reach the hub over a site-to-site VPN that blueprint 5 adds; it is not built yet. The hub is peered in both directions with two spokes, shop and intranet. The spokes are not peered with each other and cannot talk directly: peering is not transitive.
  office["Office (on-premises)<br/>192.168.10.0/24"]
  subgraph hub["vnet-hub-prod-weu<br/>10.10.0.0/22"]
    gw["GatewaySubnet<br/>10.10.0.0/27<br/>empty, for the VPN"]
    shared["snet-shared<br/>10.10.1.0/24"]
  end
  subgraph shop["vnet-shop-prod-weu<br/>10.11.0.0/22"]
    shopapp["snet-app<br/>10.11.0.0/24"]
    shopdata["snet-data<br/>10.11.1.0/24"]
  end
  nopeer["× no peering between spokes<br/>(peering is not transitive)"]
  subgraph intranet["vnet-intranet-prod-weu<br/>10.12.0.0/22"]
    intraapp["snet-app<br/>10.12.0.0/24"]
  end
  office <-. "VPN: not built yet<br/>(blueprint 5)" .-> gw
  hub <-- "peering, both ways" --> shop
  hub ~~~ nopeer
  hub <-- "peering, both ways" --> intranet
  classDef later stroke-dasharray:5 5
  classDef note fill:transparent,stroke:transparent
  class office later
  class nopeer note
```

Dashed: not built by this blueprint (the office, and the VPN that blueprint 5 adds).

> [!NOTE]
> **Peering is not transitive.** The shop and the intranet are both peered with the hub, but not
> with each other (the × in the diagram), so they cannot talk. For that, an appliance in the hub
> (a firewall or a router) would have to forward the traffic; the blueprint is ready for one but
> does not create it ([ADR 0004](../../docs/adr/0004-nsg-not-managed-firewall.md)).

## What it creates

With the address plan in [network.auto.tfvars](network.auto.tfvars):

| Resource | Names | Why |
| --- | --- | --- |
| Resource groups | `rg-hub-prod-weu`, `rg-shop-prod-weu`, `rg-intranet-prod-weu` | One per network, so each workload can have its own owner and permissions. |
| Virtual networks | `vnet-hub-…`, `vnet-shop-…`, `vnet-intranet-…` | A `/22` each: room for four `/24` subnets and to grow. |
| Subnets | `GatewaySubnet` and `snet-shared` in the hub; `snet-app` in both spokes, `snet-data` in the shop | `GatewaySubnet` is kept empty for the VPN of the office-connection blueprint. |
| Network security groups | `nsg-<subnet>-<network>`, one per subnet | Filter by address and port, free of charge. Not on `GatewaySubnet`, where Azure does not allow one. |
| Peerings | Two per spoke: `peer-vnet-hub-…-to-vnet-shop-…` and the way back | A peering only carries traffic once both halves exist. |
| Route tables | `rt-<network>` in each spoke, only when `hub.appliance_ip` is set | Send everything outside the spoke to the appliance in the hub. |

The security rules of the example: the `app` subnets of both spokes accept HTTPS from the office
only; the shop's `data` subnet accepts PostgreSQL from its own `app` subnet and denies the rest
of the virtual network, which Azure's default rules would otherwise let in. The subnets the
blueprint creates have no implicit way out to the internet; `GatewaySubnet`, which Azure
manages, keeps Azure's default.

## Rules it enforces

| Rule | How | Test |
| --- | --- | --- |
| No two ranges overlap: spokes, hub and office | Precondition on the `address_plan` output, which names the ranges at fault | `overlapping_spokes_are_rejected`<br>`spoke_overlapping_the_hub_is_rejected`<br>`spoke_overlapping_the_office_is_rejected`<br>`hub_overlapping_the_office_is_rejected`<br>`ranges_next_to_each_other_are_accepted` |
| Every spoke is peered with the hub in both directions | The [vnet-peering](../../modules/vnet-peering) module creates both halves | `every_spoke_is_peered_both_ways` |
| Spokes route through the appliance only when there is one | Route tables come from `hub.appliance_ip` | `no_route_tables_without_an_appliance`<br>`spokes_route_through_the_appliance` |
| The appliance has a usable address in a hub subnet | Validation on `hub`: not outside the hub, not in `GatewaySubnet`, not one of the five addresses Azure keeps in each subnet | `appliance_outside_the_hub_is_rejected`<br>`appliance_in_the_gateway_subnet_is_rejected`<br>`appliance_on_an_address_azure_keeps_is_rejected` |

The tests are in [tests/hub_spoke.tftest.hcl](tests/hub_spoke.tftest.hcl). A range that
overlaps stops the plan before anything is created (Terraform 1.17, from a test run, trimmed):

```text
Error: Module output value precondition failed

The ranges of the hub, the spokes and the office must not overlap.
Overlapping: intranet (10.11.0.0/22) and shop (10.11.0.0/22).
```

Inside each network, the [virtual-network](../../modules/virtual-network) module adds its own
rules: subnets inside the network and not overlapping, private ranges only, a security group per
subnet, and no rule that lets the whole internet in.

## Why it is designed this way

- **Network security groups, not a managed firewall.** A group filters by address and port and
  costs nothing; Azure Firewall inspects more but is billed by the hour, used or not. When the
  firewall would be worth it is in [ADR 0004](../../docs/adr/0004-nsg-not-managed-firewall.md).
- **The address plan is checked before anything else.** Once networks are peered, a range
  cannot change without taking the peering down, and a range shared with the office breaks the
  VPN. Both mistakes are cheap to catch here and expensive later.
- **One security group per subnet.** A shared group grows rules for every subnet at once, and a
  rule meant for one ends up opening another.
- **No implicit outbound access.** Azure is retiring it; a machine should reach the internet
  only through a path someone chose.

## What the tests do not prove

The tests run against a mocked provider ([ADR 0002](../../docs/adr/0002-validate-without-deploying.md)).
They prove the plan Terraform would send, not what Azure does with it: that the peerings come
up, that traffic is routed as described, or that Azure accepts each security rule as written.

## Using it

```bash
cd blueprints/hub-spoke
terraform init
terraform test        # no account needed
terraform plan        # needs an Azure sign-in and ARM_SUBSCRIPTION_ID
```

To use your own ranges, change `network.auto.tfvars` in your copy, or pass a file of your own
with `-var-file=<file>`, whose values win over it. The monthly cost estimate comes in a later
version.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11, < 2.0 |
| azurerm | >= 5.0, < 6.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| hub\_network | ../../modules/virtual-network | n/a |
| hub\_resource\_group | ../../modules/resource-group | n/a |
| peerings | ../../modules/vnet-peering | n/a |
| spoke\_networks | ../../modules/virtual-network | n/a |
| spoke\_resource\_groups | ../../modules/resource-group | n/a |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| hub | The hub network: its range, its subnets and, optionally, the private IP of an appliance (a firewall or a router) that will route the spokes' traffic.<br/>The blueprint does not create the appliance. With `appliance_ip` set, every spoke subnet sends traffic for anything outside its own network to it; with null, Azure's system routes apply and the spokes get no route table. | <pre>object({<br/>    address_space = string<br/>    subnets = map(object({<br/>      address_prefix = string<br/>    }))<br/>    appliance_ip = optional(string)<br/>  })</pre> | n/a | yes |
| on\_premises\_ranges | Address ranges of the office network. Nothing is created for them here: they are checked against the Azure ranges, because the office will be connected through the hub and the two sides must not share addresses. | `list(string)` | n/a | yes |
| spokes | The spoke networks, one per workload, by workload name (2 to 16 lowercase letters or digits, not `hub`). Each one gets its own resource group, network and security groups, and is peered with the hub in both directions.<br/>No two ranges may overlap: not between spokes, not with the hub and not with `on_premises_ranges`. | <pre>map(object({<br/>    address_space = string<br/>    subnets = map(object({<br/>      address_prefix = string<br/>      security_rules = optional(list(object({<br/>        name                       = string<br/>        priority                   = number<br/>        direction                  = string<br/>        access                     = string<br/>        protocol                   = string<br/>        source_address_prefixes    = list(string)<br/>        destination_port_ranges    = list(string)<br/>        destination_address_prefix = optional(string, "*")<br/>        description                = optional(string)<br/>      })), [])<br/>    }))<br/>  }))</pre> | n/a | yes |
| environment | Environment of the whole network: `dev`, `test` or `prod`. | `string` | `"prod"` | no |
| location | Azure region for every resource. Only the European regions of the resource-group module are allowed. | `string` | `"westeurope"` | no |
| owner | Team accountable for the network, for the `owner` tag. | `string` | `"platform-team"` | no |
| tags | Extra tags for every resource group, such as `cost-center`. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| address\_plan | Every range the blueprint keeps apart, by name: the hub, each spoke and the office ranges (office-1, office-2...). |
| hub | The hub network: its ID, name, resource group and subnet IDs, for the blueprints that build on it. |
| peerings | Both halves of each spoke's peering with the hub, by workload. |
| spokes | Each spoke network, by workload, in the same form as `hub`, plus its route table (null without an appliance). |
<!-- END_TF_DOCS -->
