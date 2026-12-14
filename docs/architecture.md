# Architecture

cloud-blueprints is Terraform code that is checked but never applied. This page shows how the
repository is laid out and what happens to a change.

## Layout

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

- **Modules** are small and do one thing, with inputs, outputs and their own tests. A rule that
  every blueprint needs, such as the required tags, lives in a module, so it is written and tested
  once.
- **Blueprints** are root modules: they put modules together for one design and have their own
  tests and diagram, and a monthly cost estimate as each one is finished. A blueprint can be
  applied on its own, if someone chooses to.
- Each folder with Terraform files is checked on its own, and each keeps its
  `.terraform.lock.hcl`, which pins the provider's version and the hashes of its files.

## What happens to a change

```mermaid
flowchart TD
  pr["Pull request"] --> cred{"Any cloud<br/>credential set?"}
  cred -- yes --> stop["Fail"]
  cred -- no --> tools["Install the pinned tools,<br/>checking each SHA-256"]
  tools --> static["ShellCheck · fmt · validate<br/>TFLint · Trivy · terraform-docs"]
  static --> test["terraform test<br/>with mocked providers"]
  test --> rb["roadmap-badges:<br/>progress from the test reports"]
```

The checks are [scripts/check.sh](../scripts/check.sh), so a change runs the same checks on a
laptop as in CI; installing the tools and the progress figure are CI steps. Nothing in the
pipeline signs in to a cloud, plans against a real subscription or applies anything
([ADR 0002](adr/0002-validate-without-deploying.md)).

## How a mocked test works

`terraform test` reads the `.tftest.hcl` files in a module's `tests/` folder. With
`mock_provider "azurerm"`, Terraform loads the provider's schema but never configures it: no
sign-in, no API call. Every resource "exists" with the values the configuration gives it, plus
made-up values (or the test's own `defaults`) for what Azure would compute, such as the ID. Each
`run` block plans or applies with its own variables and asserts on the result:

```hcl
run "region_outside_europe_is_rejected" {
  command = plan
  variables {
    location = "eastus"
  }
  expect_failures = [var.location] # the test passes only if this validation fails
}
```

This proves what the code decides (names, tags, which values it refuses), not what Azure would
do with the request.
