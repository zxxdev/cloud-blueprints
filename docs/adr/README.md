# Architecture decision records

Each record explains one decision: the problem, the options considered, what was chosen and what it
costs. New records copy [template.md](template.md) and take the next number.

| # | Decision | Status |
| --- | --- | --- |
| [0001](0001-terraform-not-bicep.md) | Write the blueprints in Terraform, not Bicep | accepted |
| [0002](0002-validate-without-deploying.md) | Validate the blueprints without deploying them | accepted |
| [0003](0003-tools-pinned-by-checksum.md) | Install the tools from pinned checksums, not from their actions | accepted |
| [0004](0004-nsg-not-managed-firewall.md) | Filter traffic with network security groups, not a managed firewall | accepted |
| [0005](0005-private-endpoint-not-service-endpoint.md) | Reach storage and databases through private endpoints, not service endpoints | accepted |
