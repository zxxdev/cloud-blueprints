variable "environment" {
  description = "Environment of the whole network: `dev`, `test` or `prod`."
  type        = string
  default     = "prod"
  nullable    = false
}

variable "location" {
  description = "Azure region for every resource. Only the European regions of the resource-group module are allowed."
  type        = string
  default     = "westeurope"
  nullable    = false
}

variable "owner" {
  description = "Team accountable for the network, for the `owner` tag."
  type        = string
  default     = "platform-team"
  nullable    = false
}

variable "tags" {
  description = "Extra tags for every resource group, such as `cost-center`."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "hub" {
  description = <<-EOT
    The hub network: its range, its subnets and, optionally, the private IP of an appliance (a firewall or a router) that will route the spokes' traffic.
    The blueprint does not create the appliance. With `appliance_ip` set, every spoke subnet sends traffic for anything outside its own network to it; with null, Azure's system routes apply and the spokes get no route table.
  EOT
  type = object({
    address_space = string
    subnets = map(object({
      address_prefix = string
    }))
    appliance_ip = optional(string)
  })
  nullable = false

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", var.hub.address_space)) && try(cidrsubnet(var.hub.address_space, 0, 0) == var.hub.address_space, false)
    error_message = "hub.address_space must be an IPv4 range written as its network address, such as 10.10.0.0/22."
  }

  # In a hub subnet that can hold an appliance (not the gateway's or the route server's): written
  # with that subnet's prefix, the address falls in the subnet. Azure keeps the first four
  # addresses of every subnet and the last one, so those cannot be the appliance.
  validation {
    condition = var.hub.appliance_ip == null || anytrue([
      for name, subnet in var.hub.subnets : try(
        !contains(["AzureFirewallManagementSubnet", "GatewaySubnet", "RouteServerSubnet"], name) &&
        can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$", var.hub.appliance_ip)) &&
        cidrhost("${var.hub.appliance_ip}/${split("/", subnet.address_prefix)[1]}", 0) == cidrhost(subnet.address_prefix, 0) &&
        !contains([for i in range(4) : cidrhost(subnet.address_prefix, i)], var.hub.appliance_ip) &&
        var.hub.appliance_ip != cidrhost(subnet.address_prefix, -1),
        false
      )
    ])
    error_message = "hub.appliance_ip must be a usable address (not the first four or the last, which Azure keeps) in a hub subnet other than GatewaySubnet, such as 10.10.1.4."
  }
}

variable "spokes" {
  description = <<-EOT
    The spoke networks, one per workload, by workload name (2 to 16 lowercase letters or digits, not `hub`). Each one gets its own resource group, network and security groups, and is peered with the hub in both directions.
    No two ranges may overlap: not between spokes, not with the hub and not with `on_premises_ranges`.
  EOT
  type = map(object({
    address_space = string
    subnets = map(object({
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
  }))
  nullable = false

  validation {
    condition     = length(var.spokes) > 0
    error_message = "spokes must have at least one spoke."
  }

  validation {
    condition     = alltrue([for name in keys(var.spokes) : can(regex("^[a-z][a-z0-9]{1,15}$", name)) && name != "hub"])
    error_message = "Spoke names are workload names: 2 to 16 lowercase letters or digits, starting with a letter, and not \"hub\"."
  }

  validation {
    condition = alltrue([
      for spoke in values(var.spokes) :
      can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", spoke.address_space)) && try(cidrsubnet(spoke.address_space, 0, 0) == spoke.address_space, false)
    ])
    error_message = "Every spoke's address_space must be an IPv4 range written as its network address, such as 10.11.0.0/22."
  }

  # That no two ranges overlap is checked by the preconditions of the address_plan output: a
  # validation cannot use values worked out from its own variable.
}

variable "on_premises_ranges" {
  description = "Address ranges of the office network. Nothing is created for them here: they are checked against the Azure ranges, because the office will be connected through the hub and the two sides must not share addresses."
  type        = list(string)
  nullable    = false

  validation {
    condition = alltrue([
      for range in var.on_premises_ranges :
      can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", range)) && try(cidrsubnet(range, 0, 0) == range, false)
    ])
    error_message = "Every office range must be an IPv4 range written as its network address, such as 192.168.10.0/24."
  }
}
