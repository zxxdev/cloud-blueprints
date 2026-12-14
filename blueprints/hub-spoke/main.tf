locals {
  # Every range the plan must keep apart: the hub, each spoke and the office.
  ranges = merge(
    { hub = var.hub.address_space },
    { for name, spoke in var.spokes : name => spoke.address_space },
    { for i, range in var.on_premises_ranges : "office-${i + 1}" => range },
  )

  # Each pair of overlapping ranges, compared once. Two ranges overlap when they fall in the same
  # network at the shorter of their two prefixes: cidrhost("<address>/<prefix>", 0) gives that
  # network (the same idea as in the virtual-network module). In try(): a range that is not valid
  # cannot be compared, and its own validation is the one that fails.
  range_names = keys(local.ranges)
  overlapping_pairs = flatten([
    for i, a in local.range_names : [
      for b in slice(local.range_names, i + 1, length(local.range_names)) : { a = a, b = b }
      if try(
        cidrhost("${cidrhost(local.ranges[a], 0)}/${min(tonumber(split("/", local.ranges[a])[1]), tonumber(split("/", local.ranges[b])[1]))}", 0) ==
        cidrhost("${cidrhost(local.ranges[b], 0)}/${min(tonumber(split("/", local.ranges[a])[1]), tonumber(split("/", local.ranges[b])[1]))}", 0),
        false
      )
    ]
  ])
  overlapping_ranges = [for pair in local.overlapping_pairs : "${pair.a} (${local.ranges[pair.a]}) and ${pair.b} (${local.ranges[pair.b]})"]

  # With an appliance in the hub, a spoke sends everything outside its own network to it: the
  # internet and the other spokes (which it cannot reach directly, as peering is not transitive).
  # The hub itself stays direct, because the peering's route to it is more specific than 0.0.0.0/0.
  spoke_routes = var.hub.appliance_ip == null ? {} : {
    default-via-hub = {
      address_prefix         = "0.0.0.0/0"
      next_hop_type          = "VirtualAppliance"
      next_hop_in_ip_address = var.hub.appliance_ip
    }
  }
}

module "hub_resource_group" {
  source = "../../modules/resource-group"

  workload    = "hub"
  environment = var.environment
  location    = var.location
  owner       = var.owner
  tags        = var.tags
}

module "hub_network" {
  source = "../../modules/virtual-network"

  resource_group_name = module.hub_resource_group.name
  location            = module.hub_resource_group.location
  name_suffix         = module.hub_resource_group.name_suffix
  address_space       = var.hub.address_space
  subnets             = var.hub.subnets
  tags                = module.hub_resource_group.tags
}

module "spoke_resource_groups" {
  source   = "../../modules/resource-group"
  for_each = var.spokes

  workload    = each.key
  environment = var.environment
  location    = var.location
  owner       = var.owner
  tags        = var.tags
}

module "spoke_networks" {
  source   = "../../modules/virtual-network"
  for_each = var.spokes

  resource_group_name = module.spoke_resource_groups[each.key].name
  location            = module.spoke_resource_groups[each.key].location
  name_suffix         = module.spoke_resource_groups[each.key].name_suffix
  address_space       = each.value.address_space
  subnets             = each.value.subnets
  routes              = local.spoke_routes
  tags                = module.spoke_resource_groups[each.key].tags
}

module "peerings" {
  source   = "../../modules/vnet-peering"
  for_each = var.spokes

  hub = {
    id                  = module.hub_network.id
    name                = module.hub_network.name
    resource_group_name = module.hub_network.resource_group_name
  }
  spoke = {
    id                  = module.spoke_networks[each.key].id
    name                = module.spoke_networks[each.key].name
    resource_group_name = module.spoke_networks[each.key].resource_group_name
  }
}
