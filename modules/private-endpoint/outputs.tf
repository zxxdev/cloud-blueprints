output "id" {
  description = "Resource ID of the private endpoint."
  value       = azurerm_private_endpoint.this.id
}

output "name" {
  description = "Name of the private endpoint, such as `pep-blob-orders-prod-weu`."
  value       = azurerm_private_endpoint.this.name
}

output "subnet_id" {
  description = "Subnet the endpoint takes its address from."
  value       = azurerm_private_endpoint.this.subnet_id
}

output "resource_id" {
  description = "Resource ID of the service the endpoint reaches."
  value       = one(azurerm_private_endpoint.this.private_service_connection).private_connection_resource_id
}

output "subresource" {
  description = "The part of the service the endpoint reaches, such as `blob`."
  value       = one(one(azurerm_private_endpoint.this.private_service_connection).subresource_names)
}

output "private_dns_zone_ids" {
  description = "The private DNS zones the endpoint writes its address in."
  value       = one(azurerm_private_endpoint.this.private_dns_zone_group).private_dns_zone_ids
}
