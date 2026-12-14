# 0004. Filter traffic with network security groups, not a managed firewall

- **Status:** accepted
- **Date:** 2026-12-14

## Context

The hub-and-spoke network needs to control which traffic reaches each subnet. Azure offers two
ways that fit a design this size: network security groups (NSGs) and Azure Firewall. A third,
a firewall from another vendor running as a virtual machine in the hub, works like Azure
Firewall for this decision. The blueprints are meant to be small and cheap (see the README), and
they also have to be the design a reviewer would expect.

## Options

1. **Network security groups on every subnet.** Rules by source, destination, port and protocol,
   in each subnet. Free. No inspection of the traffic's content, no filtering by domain name, and
   each subnet's rules are managed on their own.
2. **Azure Firewall in the hub, with route tables in the spokes sending traffic to it.** One
   place for the rules, filtering by domain name, threat intelligence and logs of every
   connection, and spoke-to-spoke traffic through the hub. Billed by the hour whether traffic flows
   or not (a partial hour counts as a full one), plus each gigabyte processed, on every tier
   ([pricing](https://azure.microsoft.com/pricing/details/azure-firewall/)).
3. **Both: NSGs in the spokes and a firewall in the hub.** What a production landing zone often
   does. The cost of option 2.

## Decision

Option 1. Every subnet the blueprint creates gets its own NSG, with the rules it needs on top of
Azure's defaults, and no rule may let the whole internet in. The design stays ready for option 3:
the hub has a subnet for shared services, and setting `hub.appliance_ip` gives every spoke a route
table that sends its traffic to an appliance there. The appliance itself is not created.

## Consequences

- The network costs nothing to keep: virtual networks, subnets, NSGs and route tables are free;
  peering is billed only by the gigabyte that crosses it.
- Spokes cannot talk to each other: peering is not transitive and there is nothing in the hub to
  forward the traffic. For two isolated workloads that is what is wanted.
- What NSGs cannot do, and the moment to add a firewall:
  - spokes that need to talk to each other through a single, logged control point;
  - outbound traffic that has to be limited by domain name (only `*.ubuntu.com`, say), not by
    address;
  - a requirement to inspect or log every connection, such as a compliance rule.
- How much the firewall would add will be in each blueprint's cost estimate, worked out from
  Azure's price list rather than written by hand.
