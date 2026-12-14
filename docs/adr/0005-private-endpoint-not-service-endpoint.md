# 0005. Reach storage and databases through private endpoints, not service endpoints

- **Status:** accepted
- **Date:** 2026-12-15

## Context

The workloads keep their data in a storage account and a PostgreSQL database, both managed
services that Azure gives a public address by default. The data must not be reachable from the
internet: only the workload's own subnets, and later the office through the hub, should get in.
Azure has two ways to keep a managed service's traffic inside a network.

## Options

1. **Service endpoints.** The subnet is told to reach the service over Azure's backbone, and the
   service's firewall accepts that subnet. Free and quick to set up. The service keeps its public
   address: what protects it is its firewall rules, and a mistake in them opens it to the
   internet. Only the networks with the endpoint get in; the office, over a VPN, does not. Not
   every service supports them: the PostgreSQL flexible server only takes a delegated subnet or a
   private endpoint.
2. **Private endpoints.** The service gets an address inside the network, from a subnet chosen
   for it, and its public access is turned off. Reachable from peered networks and from the
   office like any private address, and filtered by the subnet's security group. Billed by the
   hour for each endpoint and by the gigabyte that goes through it
   ([pricing](https://azure.microsoft.com/pricing/details/private-link/)). It needs a private DNS
   zone, or the service's name keeps resolving to its public address.
3. **Delegated subnet (VNet integration) for the database.** The PostgreSQL server is created
   inside a subnet of its own. Private, but the subnet can hold nothing else, the choice is made
   when the server is created, and it does not apply to storage.

## Decision

Option 2, for the storage account and the database. Both have public access off, a private
endpoint in a subnet kept for endpoints, and a private DNS zone linked to the network. The
blueprint's plan stops if either service has public access on.

## Consequences

- Nothing answers on a public address: a wrong firewall rule cannot open the data to the
  internet, because there is no public way in to open.
- One way of doing it for every service: storage, databases, Key Vault and the rest all take a
  private endpoint, the same module and the same kind of DNS zone.
- The office reaches the services through the VPN once it exists, which a service endpoint would
  not allow. It needs DNS forwarders in the hub to resolve the names (the office-connection
  blueprint).
- Each endpoint is a small fixed cost per hour. The cost estimate of each blueprint will show it.
- A service endpoint is still enough when the service may keep a public address and only
  networks in Azure use it, such as a storage account for logs that only a virtual machine
  writes to.
