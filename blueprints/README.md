# Blueprints

Each blueprint will be a folder here: a root module that puts modules from [../modules](../modules)
together, with its tests, a Mermaid diagram, the reasons for its design and a monthly cost
estimate. None is written yet; this is the plan, in order.

| # | Blueprint | What it will contain | Status |
| --- | --- | --- | --- |
| 1 | Hub-and-spoke network | A hub and two spoke networks, peered; subnets, network security groups and route tables | Planned |
| 2 | Private access | Private DNS zones and private endpoints for storage and a database; no public IPs | Planned |
| 3 | Web app | App Service, a managed database, Key Vault and a managed identity; diagnostics to Log Analytics | Planned |
| 4 | Governance | Policies (allowed regions, required tags, no public IPs), least-privilege roles, locks, a budget with alerts | Planned |
| 5 | Office connection | Site-to-site VPN, as code and as a design document compared with the alternatives | Planned |
| 6 | The same on AWS | The network and a static site on AWS, with a table of equivalent services | Planned |

None of them is kept deployed: see [ADR 0002](../docs/adr/0002-validate-without-deploying.md).
