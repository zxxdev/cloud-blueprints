output "public_network_access" {
  description = "Whether the storage account and the database answer from the internet: `Disabled` for both, or the plan stops."
  value       = local.public_network_access

  # Checked at plan time: if someone turns public access on for either service in main.tf, the
  # plan stops before anything is created.
  precondition {
    condition     = alltrue([for access in values(local.public_network_access) : access == "Disabled"])
    error_message = "Nothing in this blueprint may be reachable from the internet, but public access is on for: ${join(", ", [for name, access in local.public_network_access : name if access != "Disabled"])}."
  }
}

output "network" {
  description = "The workload's network: its ID, name, resource group and subnet IDs, to peer it with a hub."
  value = {
    id                  = module.network.id
    name                = module.network.name
    resource_group_name = module.network.resource_group_name
    subnet_ids          = module.network.subnet_ids
  }
}

output "storage_account" {
  description = "The storage account: its ID and name. Apps reach it as `<name>.blob.core.windows.net`, which resolves to the private endpoint from the linked networks."
  value = {
    id   = azurerm_storage_account.this.id
    name = azurerm_storage_account.this.name
  }
}

output "database" {
  description = "The PostgreSQL server: its ID, name and host name. The host name resolves to the private endpoint from the linked networks."
  value = {
    id   = azurerm_postgresql_flexible_server.this.id
    name = azurerm_postgresql_flexible_server.this.name
    fqdn = azurerm_postgresql_flexible_server.this.fqdn
  }
}

output "private_endpoints" {
  description = "Each private endpoint, by service (`blob`, `psql`): its name, the subnet it is in, what it reaches and the DNS zones it writes in."
  value = {
    for name, endpoint in module.private_endpoints : name => {
      name                 = endpoint.name
      subnet_id            = endpoint.subnet_id
      resource_id          = endpoint.resource_id
      subresource          = endpoint.subresource
      private_dns_zone_ids = endpoint.private_dns_zone_ids
    }
  }
}

output "private_dns_zones" {
  description = "Each private DNS zone, by service: its ID, name and the networks linked to it."
  value = {
    for name, zone in module.private_dns_zones : name => {
      id                 = zone.id
      name               = zone.name
      linked_network_ids = zone.linked_network_ids
    }
  }
}
