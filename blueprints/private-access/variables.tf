variable "environment" {
  description = "Environment of the workload: `dev`, `test` or `prod`."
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
  description = "Team accountable for the workload, for the `owner` tag."
  type        = string
  default     = "orders-team"
  nullable    = false
}

variable "tags" {
  description = "Extra tags for every resource, such as `cost-center`."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "workload" {
  description = "Name of the workload that owns the storage and the database, for every name and the `workload` tag."
  type        = string
  default     = "orders"
  nullable    = false
}

variable "network" {
  description = <<-EOT
    The workload's network: its range and its subnets, in the form of the virtual-network module. One subnet holds the private endpoints (see `endpoint_subnet`); its security rules decide who reaches the storage and the database.
    To add the workload to the hub-and-spoke blueprint, pick a range that is free in its address plan and peer the network with the hub.
  EOT
  type = object({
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
  })
  nullable = false
}

variable "endpoint_subnet" {
  description = "The subnet of `network` that holds the private endpoints, by its short name."
  type        = string
  default     = "endpoints"
  nullable    = false

  validation {
    condition     = contains(keys(var.network.subnets), var.endpoint_subnet)
    error_message = "endpoint_subnet must be one of the subnets in network.subnets."
  }
}

variable "linked_networks" {
  description = <<-EOT
    Other networks that must reach the storage and the database by name, by a short name: usually the hub, whose DNS forwarders answer for the office. The workload's own network is always linked.
    An Azure network can be linked to only one zone of each name. With several workloads behind the same hub, the zones belong in the hub instead, created once (see the blueprint's README).
  EOT
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = !contains(keys(var.linked_networks), var.workload)
    error_message = "linked_networks must not use the workload's name: its own network is linked under that name already."
  }
}

variable "storage_replication" {
  description = "How the storage account keeps copies of the data: `LRS` (three copies in one datacentre, the cheapest), `ZRS` (across the region's zones), `GRS` or `GZRS` (also in a second region)."
  type        = string
  default     = "LRS"
  nullable    = false

  validation {
    condition     = contains(["LRS", "ZRS", "GRS", "GZRS"], var.storage_replication)
    error_message = "storage_replication must be LRS, ZRS, GRS or GZRS."
  }
}

variable "database_admin" {
  description = <<-EOT
    The Microsoft Entra group (or user, or service principal) that administers the database. The server takes no passwords: people and the app sign in with Entra ID, so there is no password to keep in the code, the state or a vault.
    `object_id` is the group's object ID in Entra ID; `principal_name` its display name.
  EOT
  type = object({
    object_id      = string
    principal_name = string
    principal_type = optional(string, "Group")
  })
  nullable = false

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.database_admin.object_id))
    error_message = "database_admin.object_id must be an object ID from Entra ID, such as 00000000-0000-0000-0000-000000000000, in lowercase."
  }

  validation {
    condition     = contains(["Group", "User", "ServicePrincipal"], var.database_admin.principal_type)
    error_message = "database_admin.principal_type must be Group, User or ServicePrincipal."
  }
}
