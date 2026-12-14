locals {
  # Subnets Azure manages itself: they need this exact name, and a security group or a route
  # table of ours would get in their way (a VPN gateway, for one, does not work with an NSG).
  azure_managed_subnets = ["AzureFirewallManagementSubnet", "AzureFirewallSubnet", "GatewaySubnet", "RouteServerSubnet"]

  # The ranges Azure networks should use: the private ones of RFC 1918.
  private_ranges = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]

  # Terraform has no function to compare two ranges, so the checks use one idea: write an address
  # with a shorter prefix and cidrhost(..., 0) gives back the network it falls in. Two ranges
  # overlap when they fall in the same network at the shorter of their two prefixes, and a range
  # is inside another when it falls in it at the other's prefix.
  #
  # Each comparison is wrapped in try(): with a range that is not valid it cannot be worked out,
  # and the validation that reports the invalid range is the one that has to fail.
  address_space_prefix = try(tonumber(split("/", var.address_space)[1]), 0)

  # Subnets outside the network, by name, with their range.
  subnets_outside = {
    for name, subnet in var.subnets : name => subnet.address_prefix
    if !try(
      tonumber(split("/", subnet.address_prefix)[1]) >= local.address_space_prefix &&
      cidrhost("${cidrhost(subnet.address_prefix, 0)}/${local.address_space_prefix}", 0) == cidrhost(var.address_space, 0),
      true
    )
  }

  # Each pair of overlapping subnets, compared once (a with the names after it).
  subnet_names = keys(var.subnets)
  overlapping_subnet_pairs = flatten([
    for i, a in local.subnet_names : [
      for b in slice(local.subnet_names, i + 1, length(local.subnet_names)) : { a = a, b = b }
      if try(
        cidrhost("${cidrhost(var.subnets[a].address_prefix, 0)}/${min(tonumber(split("/", var.subnets[a].address_prefix)[1]), tonumber(split("/", var.subnets[b].address_prefix)[1]))}", 0) ==
        cidrhost("${cidrhost(var.subnets[b].address_prefix, 0)}/${min(tonumber(split("/", var.subnets[a].address_prefix)[1]), tonumber(split("/", var.subnets[b].address_prefix)[1]))}", 0),
        false
      )
    ]
  ])
  overlapping_subnets = [
    for pair in local.overlapping_subnet_pairs :
    "${pair.a} (${var.subnets[pair.a].address_prefix}) and ${pair.b} (${var.subnets[pair.b].address_prefix})"
  ]
  # Sources that mean "the whole internet" in a security rule, in lowercase.
  internet_sources = ["*", "0.0.0.0/0", "any", "internet"]

  # Subnets that take our security group and, when there are routes, our route table.
  own_subnets = { for name, subnet in var.subnets : name => subnet if !contains(local.azure_managed_subnets, name) }
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.address_space]
  tags                = var.tags

  # Checks on the address plan as a whole. They stop the plan before anything is created, and
  # they name the subnets at fault.
  lifecycle {
    precondition {
      condition     = length(local.subnets_outside) == 0
      error_message = "Every subnet must be inside the network's address_space (${var.address_space}). Outside: ${join(", ", [for name, prefix in local.subnets_outside : "${name} (${prefix})"])}."
    }

    precondition {
      condition     = length(local.overlapping_subnets) == 0
      error_message = "Subnet ranges must not overlap. Overlapping: ${join("; ", local.overlapping_subnets)}."
    }
  }
}

resource "azurerm_subnet" "this" {
  for_each = var.subnets

  name                 = contains(local.azure_managed_subnets, each.key) ? each.key : "snet-${each.key}"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [each.value.address_prefix]

  # No implicit way out to the internet: Azure is retiring it, and a machine here should only
  # reach the internet through a path someone chose (an appliance in the hub, a NAT gateway).
  # Left to Azure's default on the subnets it manages.
  default_outbound_access_enabled = contains(local.azure_managed_subnets, each.key) ? null : false

  # Azure leaves private endpoints out of a subnet's security group and route table unless this
  # is on. On, a private endpoint here is filtered by the same rules as everything else.
  private_endpoint_network_policies = contains(local.azure_managed_subnets, each.key) ? null : "Enabled"
}

resource "azurerm_network_security_group" "this" {
  for_each = local.own_subnets

  name                = "nsg-${each.key}-${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  # On top of these, every security group has Azure's default rules: traffic inside the virtual
  # network and from the load balancer is allowed, and anything else coming in is denied.
  dynamic "security_rule" {
    for_each = each.value.security_rules

    content {
      name              = security_rule.value.name
      description       = security_rule.value.description
      priority          = security_rule.value.priority
      direction         = security_rule.value.direction
      access            = security_rule.value.access
      protocol          = security_rule.value.protocol
      source_port_range = "*"

      # Azure takes a service tag (VirtualNetwork, Internet) or * only in the single-value field,
      # not in the list one, so a single value goes there.
      source_address_prefix      = length(security_rule.value.source_address_prefixes) == 1 ? security_rule.value.source_address_prefixes[0] : null
      source_address_prefixes    = length(security_rule.value.source_address_prefixes) > 1 ? security_rule.value.source_address_prefixes : null
      destination_port_range     = length(security_rule.value.destination_port_ranges) == 1 ? security_rule.value.destination_port_ranges[0] : null
      destination_port_ranges    = length(security_rule.value.destination_port_ranges) > 1 ? security_rule.value.destination_port_ranges : null
      destination_address_prefix = security_rule.value.destination_address_prefix
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = local.own_subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}

resource "azurerm_route_table" "this" {
  count = length(var.routes) > 0 ? 1 : 0

  name                = "rt-${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  dynamic "route" {
    for_each = var.routes

    content {
      name                   = route.key
      address_prefix         = route.value.address_prefix
      next_hop_type          = route.value.next_hop_type
      next_hop_in_ip_address = route.value.next_hop_in_ip_address
    }
  }
}

resource "azurerm_subnet_route_table_association" "this" {
  for_each = length(var.routes) > 0 ? local.own_subnets : {}

  subnet_id      = azurerm_subnet.this[each.key].id
  route_table_id = azurerm_route_table.this[0].id
}
