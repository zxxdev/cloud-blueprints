variable "resource_group_name" {
  description = "Resource group for the private endpoint, usually the workload's."
  type        = string
  nullable    = false
}

variable "location" {
  description = "Azure region of the private endpoint: the region of its network."
  type        = string
  nullable    = false
}

variable "name_suffix" {
  description = "The `name_suffix` output of the resource-group module, such as `orders-prod-weu`. The endpoint is named `pep-<service>-<name_suffix>`."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,15}-(dev|test|prod)-[a-z]{3}$", var.name_suffix))
    error_message = "name_suffix must be <workload>-<environment>-<region code>, such as orders-prod-weu: use the name_suffix output of the resource-group module."
  }
}

variable "service" {
  description = "Short name of the service behind the endpoint, for the endpoint's name, such as `blob` or `psql`."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,15}$", var.service))
    error_message = "service must be 2 to 16 lowercase letters or digits, starting with a letter, such as blob."
  }
}

variable "subnet_id" {
  description = "Subnet the endpoint takes its private address from."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.Network/virtualNetworks/[^/]+/subnets/[^/]+$", var.subnet_id))
    error_message = "subnet_id must be the resource ID of a subnet."
  }
}

variable "resource_id" {
  description = "Resource ID of the service the endpoint reaches, such as a storage account or a PostgreSQL server."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/[^/]+/.+$", var.resource_id))
    error_message = "resource_id must be the resource ID of an Azure resource."
  }
}

variable "subresource" {
  description = "Which part of the service the endpoint reaches, as Azure names it: `blob` for a storage account's blobs, `postgresqlServer` for a PostgreSQL flexible server."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z]+$", var.subresource))
    error_message = "subresource must be one word, such as blob or postgresqlServer."
  }
}

variable "private_dns_zone_id" {
  description = "Resource ID of the private DNS zone the endpoint writes its address in, from the private-dns-zone module. Without it, the service's name keeps resolving to its public address."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.Network/privateDnsZones/privatelink\\.[^/]+$", var.private_dns_zone_id))
    error_message = "private_dns_zone_id must be the resource ID of a privatelink private DNS zone."
  }
}

variable "tags" {
  description = "Tags for the endpoint, usually the `tags` output of the resource-group module."
  type        = map(string)
  default     = {}
  nullable    = false
}
