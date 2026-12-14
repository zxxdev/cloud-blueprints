output "address_plan" {
  description = "Every range the blueprint keeps apart, by name: the hub, each spoke and the office ranges (office-1, office-2...)."
  value       = local.ranges

  # The address plan as a whole. Checked at plan time, before anything is created; changing a
  # range once networks are peered means taking them down, so a mistake has to stop here.
  precondition {
    condition     = length(local.overlapping_ranges) == 0
    error_message = "The ranges of the hub, the spokes and the office must not overlap. Overlapping: ${join("; ", local.overlapping_ranges)}."
  }
}

output "hub" {
  description = "The hub network: its ID, name, resource group and subnet IDs, for the blueprints that build on it."
  value = {
    id                  = module.hub_network.id
    name                = module.hub_network.name
    resource_group_name = module.hub_network.resource_group_name
    subnet_ids          = module.hub_network.subnet_ids
  }
}

output "spokes" {
  description = "Each spoke network, by workload, in the same form as `hub`, plus its route table (null without an appliance)."
  value = {
    for name, network in module.spoke_networks : name => {
      id                  = network.id
      name                = network.name
      resource_group_name = network.resource_group_name
      subnet_ids          = network.subnet_ids
      route_table_id      = network.route_table_id
    }
  }
}

output "peerings" {
  description = "Both halves of each spoke's peering with the hub, by workload."
  value = {
    for name, peering in module.peerings : name => {
      hub_to_spoke = peering.hub_to_spoke
      spoke_to_hub = peering.spoke_to_hub
    }
  }
}
