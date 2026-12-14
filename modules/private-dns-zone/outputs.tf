output "id" {
  description = "Resource ID of the zone, for the private endpoints that register in it."
  value       = azurerm_private_dns_zone.this.id
}

output "name" {
  description = "Name of the zone."
  value       = azurerm_private_dns_zone.this.name
}

output "linked_network_ids" {
  description = "Resource ID of each linked network, by the short name given in `linked_networks`."
  value       = { for name, link in azurerm_private_dns_zone_virtual_network_link.this : name => link.virtual_network_id }
}
