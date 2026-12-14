# cloud-blueprints

Azure infrastructure designs as Terraform code, checked on every change without any cloud account.

```mermaid
flowchart LR
  accTitle: How a change is checked
  accDescr: A change to the Terraform code goes through static checks and tests against a simulated Azure, and CI says pass or fail. Nothing is applied to a real Azure subscription.
  change["Change to the<br/>Terraform code"] --> checks["fmt · validate<br/>TFLint · Trivy"]
  checks --> tests["terraform test<br/>simulated Azure"]
  tests --> result["Pass or fail<br/>in CI"]
  tests -. never applied .-> azure["Real Azure<br/>no account, no cost"]
  classDef off stroke-dasharray:5 5
  classDef main stroke-width:3px
  class azure off
  class result main
```

[![CI](https://github.com/zxxdev/cloud-blueprints/actions/workflows/ci.yml/badge.svg)](https://github.com/zxxdev/cloud-blueprints/actions/workflows/ci.yml)
[![CodeQL](https://github.com/zxxdev/cloud-blueprints/actions/workflows/codeql.yml/badge.svg)](https://github.com/zxxdev/cloud-blueprints/actions/workflows/codeql.yml)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

> [!IMPORTANT]
> **Nothing here is deployed, on purpose.** Running cloud infrastructure costs money every hour,
> so each design is checked as code, the way a change is reviewed before it is applied. What that
> proves, and what it cannot: [What is checked](#what-is-checked-and-what-is-not).

**Status:** the checks, CI and the first two blueprints (the hub-and-spoke network and private
access) are done. The other four come next, one at a time ([plan](blueprints/README.md)).

## Contents

- [Why it exists](#why-it-exists)
- [What is in it](#what-is-in-it)
- [Quick start](#quick-start)
- [How it works](#how-it-works)
- [Design decisions](#design-decisions)
- [What is checked, and what is not](#what-is-checked-and-what-is-not)
- [Development](#development)
- [Security](#security)
- [Limitations and roadmap](#limitations-and-roadmap)
- [Licence](#licence)

## Why it exists

Designing cloud infrastructure in a portal teaches the concepts; writing it as code is what makes
it reviewable, repeatable and testable. This repository takes the designs covered by the Azure
administration, networking and architecture exams and writes them as
Terraform: a hub-and-spoke network, private access to managed services, a web app without
passwords, governance rules, an office VPN, and one equivalent on AWS.

Each blueprint is kept deliberately small and cheap. A personal project with an architecture that
would cost thousands a month would not be credible, so each design says what it leaves out and
when you would need it.

## What is in it

| Part | What it is | Status |
| --- | --- | --- |
| [modules/resource-group](modules/resource-group) | Resource group: name built from its inputs, European regions only, four tags the caller cannot replace | Done, with tests |
| [modules/virtual-network](modules/virtual-network) | Virtual network, subnets, a security group per subnet and an optional route table; refuses overlapping or public ranges | Done, with tests |
| [modules/vnet-peering](modules/vnet-peering) | Both halves of a hub-to-spoke peering, always together | Done, with tests |
| [modules/private-endpoint](modules/private-endpoint) | Private endpoint for a service, with its address written in a private DNS zone | Done, with tests |
| [modules/private-dns-zone](modules/private-dns-zone) | Private DNS zone for private endpoints, linked to the networks that use them | Done, with tests |
| [blueprints/hub-spoke](blueprints/hub-spoke) | Hub-and-spoke network: a hub, two spokes, peerings, security groups, routes through the hub | Done, with tests; cost estimate to come |
| [blueprints/private-access](blueprints/private-access) | Storage and a PostgreSQL database with public access off, reached through private endpoints; no keys or passwords | Done, with tests; cost estimate to come |
| [blueprints/](blueprints/README.md) | Four more designs: web app, governance, office VPN, the same on AWS | Planned |

The module in use:

```hcl
module "rg" {
  source = "./modules/resource-group"

  workload    = "shop"
  environment = "prod"
  location    = "westeurope"
  owner       = "platform-team"
}
# rg-shop-prod-weu, tagged workload, environment, owner and managed-by = terraform
```

Asking for a region outside the list fails before anything is planned (Terraform 1.17, from a
test run, trimmed):

```text
Error: Invalid value for variable

    ├────────────────
    │ local.region_codes is object with 6 attributes
    │ var.location is "eastus"

location must be one of the allowed European regions: francecentral,
germanywestcentral, northeurope, spaincentral, swedencentral, westeurope.
```

## Quick start

No install needed: the [latest CI run on main](https://github.com/zxxdev/cloud-blueprints/actions/workflows/ci.yml?query=branch%3Amain)
shows every check, and its summary has the progress report.

To run it yourself, on Linux (x86-64), with no cloud account:

```bash
git clone https://github.com/zxxdev/cloud-blueprints.git
cd cloud-blueprints
./scripts/install-tools.sh ~/.local/bin   # pinned versions, each checked against its SHA-256
./scripts/check.sh                        # everything CI runs
```

## How it works

Modules are small, tested pieces; each blueprint puts them together for one design.

```mermaid
flowchart LR
  accTitle: Which modules each blueprint uses
  accDescr: resource-group feeds every blueprint; virtual-network feeds both finished blueprints; vnet-peering feeds hub-and-spoke; private-endpoint and private-dns-zone feed private access; the planned web app is dashed.
  subgraph modules["modules/ (reusable pieces)"]
    rg["resource-group<br/>name and required tags"]
    net["virtual-network<br/>subnets, NSGs, routes"]
    peer["vnet-peering<br/>both halves"]
    pep["private-endpoint<br/>private address, DNS record"]
    dns["private-dns-zone<br/>zone, network links"]
  end
  subgraph blueprints["blueprints/ (designs built from them)"]
    hub["hub-and-spoke"]
    priv["private access"]
    web["web app<br/>(planned)"]
  end
  rg --> hub & priv
  rg -.-> web
  net --> hub & priv
  peer --> hub
  pep & dns --> priv
  classDef planned stroke-dasharray:5 5
  class web planned
```

A change goes through the checks below, in that order. The pipeline and an example of a test
against the simulated provider are in [docs/architecture.md](docs/architecture.md).

## Design decisions

| Decision | Why, in short |
| --- | --- |
| [Terraform, not Bicep](docs/adr/0001-terraform-not-bicep.md) | One language for Azure and AWS, and tests with mocked providers that need no account. |
| [Validate without deploying](docs/adr/0002-validate-without-deploying.md) | Every change is checked for free and with no secret; what stays unproved is written down. |
| [Tools pinned by checksum](docs/adr/0003-tools-pinned-by-checksum.md) | After the Trivy action was compromised in March 2026, CI downloads each tool and checks its SHA-256 instead of running its action. |
| [NSGs, not a managed firewall](docs/adr/0004-nsg-not-managed-firewall.md) | Security groups are free and enough for isolated workloads; the firewall is billed by the hour, and the ADR says when it becomes worth it. |
| [Private endpoints, not service endpoints](docs/adr/0005-private-endpoint-not-service-endpoint.md) | The data has no public address to open by mistake, and the office can reach it over the VPN; each endpoint is a small hourly cost. |

## What is checked, and what is not

On every change, CI runs [scripts/check.sh](scripts/check.sh):

| Check | What it proves |
| --- | --- |
| No cloud credentials | The run cannot reach Azure, even by mistake: the first step fails if any credential is set. |
| [ShellCheck](https://github.com/koalaman/shellcheck) | The scripts have no common shell mistakes. |
| `terraform fmt`, `terraform validate` | The code is formatted and valid for the provider's schema. |
| [TFLint](https://github.com/terraform-linters/tflint) with the azurerm ruleset | Terraform conventions, documented variables and outputs, valid Azure SKUs and sizes. |
| [Trivy](https://github.com/aquasecurity/trivy) | No known insecure configuration and no secret in the files. Any finding fails. |
| [terraform-docs](https://github.com/terraform-docs/terraform-docs) | Each module's and blueprint's README lists its current inputs and outputs. |
| `terraform test` with mocked providers | The logic: names, tags, refused values, address ranges that do not overlap, peerings in both directions, routes, no public access, private endpoints and their DNS zones. |

**Not proved**, because nothing reaches Azure:

- Azure accepting the request: a name already taken, a quota, a SKU not offered in the region, a
  policy that denies it.
- Behaviour once running: routing, DNS.
- Bugs in the provider itself.

Details in [ADR 0002](docs/adr/0002-validate-without-deploying.md).

[progress.yml](progress.yml) lists the design rules and blueprints to build. CI turns the test
reports into a progress figure with [roadmap-badges](https://github.com/zxxdev/roadmap-badges),
shown in the job summary; the progress badges will be published in a later version.

## Development

Requirements and the full list of commands are in [CONTRIBUTING.md](CONTRIBUTING.md).

```text
modules/<name>/           main.tf, variables.tf, outputs.tf, versions.tf, README.md,
                          tests/<name>.tftest.hcl and .terraform.lock.hcl
blueprints/<name>/        a design: the same files, plus network.auto.tfvars with its
                          example values
scripts/check.sh          every check, the same locally and in CI
scripts/install-tools.sh  the pinned tool versions and their SHA-256
docs/                     architecture and decision records
progress.yml              what the project sets out to do, for roadmap-badges
```

## Security

The examples use made-up values only: no real subscription, tenant, domain or name. Vulnerabilities
are reported privately, as [SECURITY.md](SECURITY.md) explains.

## Limitations and roadmap

- Nothing is deployed, so nothing proves that Azure accepts the code (see above).
- Only Azure for now; the AWS blueprint is the last one.
- The install script only knows Linux on x86-64.
- Next: the blueprints in [blueprints/README.md](blueprints/README.md), in order, each with its
  diagram, its tests and a monthly cost estimate.

## Licence

[MIT](LICENSE).
