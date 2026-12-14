output "id" {
  description = "Resource ID of the resource group."
  value       = azurerm_resource_group.this.id
}

output "name" {
  description = "Name of the resource group, such as `rg-shop-prod-weu`."
  value       = azurerm_resource_group.this.name
}

output "location" {
  description = "Azure region of the resource group."
  value       = azurerm_resource_group.this.location
}

output "tags" {
  description = "All the tags on the resource group: the required ones and the extra ones. Resources in the group can take them as they are."
  value       = azurerm_resource_group.this.tags
}
