variable "name" {
  description = "Name of the zone: the `privatelink.` zone Azure documents for the service, such as `privatelink.blob.core.windows.net`. Another name would not be used by Azure's DNS for the service's private endpoints."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^privatelink\\.[a-z0-9-]+(\\.[a-z0-9-]+)+$", var.name))
    error_message = "name must be a privatelink zone in lowercase, such as privatelink.blob.core.windows.net."
  }
}

variable "resource_group_name" {
  description = "Resource group for the zone, usually the one of the workload or of the hub."
  type        = string
  nullable    = false
}

variable "linked_networks" {
  description = "Networks whose machines resolve names through this zone, by a short name used in the link's name (such as `hub` or `orders`). Every network that reaches the private endpoints needs a link, or the service's name keeps resolving to its public address."
  type        = map(string)
  nullable    = false

  validation {
    condition     = length(var.linked_networks) > 0
    error_message = "linked_networks must have at least one network: a zone no network uses does nothing."
  }

  validation {
    condition     = alltrue([for name in keys(var.linked_networks) : can(regex("^[a-z][a-z0-9-]{1,30}$", name))])
    error_message = "Network names in linked_networks must be 2 to 31 lowercase letters, digits or hyphens, starting with a letter."
  }

  validation {
    condition = alltrue([
      for id in values(var.linked_networks) :
      can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.Network/virtualNetworks/[^/]+$", id))
    ])
    error_message = "Every value of linked_networks must be the resource ID of a virtual network."
  }
}

variable "tags" {
  description = "Tags for the zone and its links, usually the `tags` output of the resource-group module."
  type        = map(string)
  default     = {}
  nullable    = false
}
