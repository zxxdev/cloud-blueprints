# Blueprints

Each blueprint is a folder here: a root module that puts modules from [../modules](../modules)
together, with its tests, a Mermaid diagram, the reasons for its design and a monthly cost
estimate. They are written in this order.

| # | Blueprint | What it contains | Status |
| --- | --- | --- | --- |
| 1 | [Hub-and-spoke network](hub-spoke/README.md) | A hub and two spoke networks, peered; subnets, network security groups and route tables | Done, with tests; cost estimate to come |
| 2 | [Private access](private-access/README.md) | Private DNS zones and private endpoints for storage and a database; no public access, no keys or passwords | Done, with tests; cost estimate to come |
| 3 | Web app | App Service, a managed database, Key Vault and a managed identity; diagnostics to Log Analytics | Planned |
| 4 | Governance | Policies (allowed regions, required tags, no public IPs), least-privilege roles, locks, a budget with alerts | Planned |
| 5 | Office connection | Site-to-site VPN, as code and as a design document compared with the alternatives | Planned |
| 6 | The same on AWS | The network and a static site on AWS, with a table of equivalent services | Planned |

None of them is kept deployed: see [ADR 0002](../docs/adr/0002-validate-without-deploying.md).
