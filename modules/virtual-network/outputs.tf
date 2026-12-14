output "id" {
  description = "Resource ID of the virtual network."
  value       = azurerm_virtual_network.this.id
}

output "name" {
  description = "Name of the virtual network, such as `vnet-shop-prod-weu`."
  value       = azurerm_virtual_network.this.name
}

output "resource_group_name" {
  description = "Resource group the network is in."
  value       = azurerm_virtual_network.this.resource_group_name
}

output "address_space" {
  description = "Address range of the network."
  value       = var.address_space
}

output "subnet_ids" {
  description = "Resource ID of each subnet, by the short name given in `subnets`."
  value       = { for name, subnet in azurerm_subnet.this : name => subnet.id }
}

output "subnet_address_prefixes" {
  description = "Address range of each subnet, by short name."
  value       = { for name, subnet in var.subnets : name => subnet.address_prefix }
}

output "network_security_group_ids" {
  description = "Resource ID of the security group of each subnet that has one, by short name."
  value       = { for name, nsg in azurerm_network_security_group.this : name => nsg.id }
}

output "route_table_id" {
  description = "Resource ID of the route table, or null when `routes` is empty."
  value       = one(azurerm_route_table.this[*].id)
}

output "routes" {
  description = "The routes in the route table, by name, as Terraform will set them; empty without a route table."
  value = {
    for route in try(azurerm_route_table.this[0].route, []) : route.name => {
      address_prefix         = route.address_prefix
      next_hop_type          = route.next_hop_type
      next_hop_in_ip_address = route.next_hop_in_ip_address
    }
  }
}
