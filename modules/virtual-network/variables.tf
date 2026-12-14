variable "resource_group_name" {
  description = "Resource group for the network and everything the module creates with it, such as the `name` output of the resource-group module."
  type        = string
  nullable    = false
}

variable "location" {
  description = "Azure region, the same as the resource group's."
  type        = string
  nullable    = false
}

variable "name_suffix" {
  description = "End of every name: `<workload>-<environment>-<region code>`, as the `name_suffix` output of the resource-group module gives it. The network is called `vnet-<name_suffix>`."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,15}-(dev|test|prod)-[a-z]{3}$", var.name_suffix))
    error_message = "name_suffix must look like shop-prod-weu: use the name_suffix output of the resource-group module."
  }
}

variable "address_space" {
  description = "Address range of the network, in CIDR notation, such as `10.11.0.0/22`. It must be private (RFC 1918) and written as the network address."
  type        = string
  nullable    = false

  # A range is valid when it is IPv4 and written as its network address: cidrsubnet(x, 0, 0)
  # rewrites 10.11.1.0/22 as 10.11.0.0/22, and a range written the first way is almost always a
  # typo.
  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", var.address_space)) && try(cidrsubnet(var.address_space, 0, 0) == var.address_space, false)
    error_message = "address_space must be an IPv4 range written as its network address, such as 10.11.0.0/22 (not 10.11.1.0/22)."
  }

  # Inside a private range: written with that range's prefix, the address falls in that range's
  # network (cidrhost(..., 0) gives the network an address falls in). Not checked when the range
  # is not valid: the validation above reports it.
  validation {
    condition = !can(cidrhost(var.address_space, 0)) || anytrue([
      for range in local.private_ranges :
      tonumber(split("/", var.address_space)[1]) >= tonumber(split("/", range)[1]) &&
      cidrhost("${cidrhost(var.address_space, 0)}/${split("/", range)[1]}", 0) == cidrhost(range, 0)
    ])
    error_message = "address_space must be inside a private range: 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16."
  }
}

variable "subnets" {
  description = <<-EOT
    Subnets, by short name. Each one gets the network security group `nsg-<name>-<name_suffix>`, with the rules given here on top of Azure's defaults, and is called `snet-<name>`. The subnets Azure manages itself (`GatewaySubnet`, `AzureFirewallSubnet`, `AzureFirewallManagementSubnet` and `RouteServerSubnet`) keep their exact name and take no security group or route table.
    Every range must be inside `address_space`, and no two may overlap. A rule cannot let in traffic from the whole internet.
  EOT
  type = map(object({
    address_prefix = string
    security_rules = optional(list(object({
      name                       = string
      priority                   = number
      direction                  = string
      access                     = string
      protocol                   = string
      source_address_prefixes    = list(string)
      destination_port_ranges    = list(string)
      destination_address_prefix = optional(string, "*")
      description                = optional(string)
    })), [])
  }))
  nullable = false

  validation {
    condition     = length(var.subnets) > 0
    error_message = "subnets must have at least one subnet."
  }

  validation {
    condition = alltrue([
      for name in keys(var.subnets) :
      contains(local.azure_managed_subnets, name) || can(regex("^[a-z][a-z0-9-]{1,30}$", name))
    ])
    error_message = "Subnet names must be 2 to 31 lowercase letters, digits or hyphens, starting with a letter, or one of ${join(", ", local.azure_managed_subnets)}."
  }

  validation {
    condition = alltrue([
      for subnet in values(var.subnets) :
      can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", subnet.address_prefix)) && try(cidrsubnet(subnet.address_prefix, 0, 0) == subnet.address_prefix, false) &&
      try(tonumber(split("/", subnet.address_prefix)[1]) <= 29, false)
    ])
    error_message = "Every address_prefix must be an IPv4 range written as its network address, such as 10.11.1.0/24, and no smaller than a /29, the smallest subnet Azure accepts."
  }

  # That the subnets are inside the network and do not overlap is checked by the preconditions
  # of the network in main.tf: a validation cannot use values worked out from its own variable.

  validation {
    condition = alltrue([
      for name in local.azure_managed_subnets : length(try(var.subnets[name].security_rules, [])) == 0
    ])
    error_message = "${join(", ", local.azure_managed_subnets)} take no security group, so they cannot have security_rules."
  }

  validation {
    condition = alltrue(flatten([
      for subnet in values(var.subnets) : [
        for rule in subnet.security_rules :
        rule.priority >= 100 && rule.priority <= 4096 &&
        contains(["Inbound", "Outbound"], rule.direction) &&
        contains(["Allow", "Deny"], rule.access) &&
        contains(["Tcp", "Udp", "Icmp", "*"], rule.protocol) &&
        length(rule.source_address_prefixes) > 0 && length(rule.destination_port_ranges) > 0
      ]
    ]))
    error_message = "Each security rule needs a priority from 100 to 4096, direction Inbound or Outbound, access Allow or Deny, protocol Tcp, Udp, Icmp or *, and at least one source and one port range."
  }

  # Azure takes a service tag (VirtualNetwork) or * only as a single value: in a list of several,
  # each source must be an address or a range and each port a number or a range of numbers. The
  # module puts a single value in the single-value field (see main.tf).
  validation {
    condition = alltrue(flatten([
      for subnet in values(var.subnets) : [
        for rule in subnet.security_rules :
        (length(rule.source_address_prefixes) == 1 || alltrue([
          for source in rule.source_address_prefixes : can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+(/[0-9]+)?$", source))
        ])) &&
        (length(rule.destination_port_ranges) == 1 || alltrue([
          for port in rule.destination_port_ranges : can(regex("^[0-9]+(-[0-9]+)?$", port))
        ]))
      ]
    ]))
    error_message = "A rule with several sources or several ports can only list addresses, ranges and port numbers: a service tag such as VirtualNetwork, or *, has to be the only value."
  }

  # Azure refuses two rules of one security group with the same name, or with the same priority
  # in the same direction.
  validation {
    condition = alltrue([
      for subnet in values(var.subnets) :
      length(distinct([for rule in subnet.security_rules : rule.name])) == length(subnet.security_rules) &&
      length(distinct([for rule in subnet.security_rules : "${rule.direction}-${rule.priority}"])) == length(subnet.security_rules)
    ])
    error_message = "In each subnet, every security rule needs its own name, and its own priority within its direction."
  }

  validation {
    condition = alltrue(flatten([
      for subnet in values(var.subnets) : [
        for rule in subnet.security_rules :
        !(rule.direction == "Inbound" && rule.access == "Allow" &&
        length(setintersection([for source in rule.source_address_prefixes : lower(source)], local.internet_sources)) > 0)
      ]
    ]))
    error_message = "No rule may allow inbound traffic from the whole internet (*, 0.0.0.0/0, Internet or Any): allow only the ranges that need to come in."
  }
}

variable "routes" {
  description = "Routes for a route table attached to every subnet except the ones Azure manages. Empty: no route table, and Azure's system routes apply. `next_hop_in_ip_address` is needed, and only allowed, with `VirtualAppliance`."
  type = map(object({
    address_prefix         = string
    next_hop_type          = string
    next_hop_in_ip_address = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for route in values(var.routes) :
      contains(["VirtualAppliance", "VnetLocal", "Internet", "VirtualNetworkGateway", "None"], route.next_hop_type) &&
      (route.next_hop_type == "VirtualAppliance") == (route.next_hop_in_ip_address != null)
    ])
    error_message = "next_hop_type must be VirtualAppliance, VnetLocal, Internet, VirtualNetworkGateway or None, and next_hop_in_ip_address is set only, and always, for VirtualAppliance."
  }
}

variable "tags" {
  description = "Tags for every resource the module creates, such as the `tags` output of the resource-group module."
  type        = map(string)
  default     = {}
  nullable    = false
}
