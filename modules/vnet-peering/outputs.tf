output "hub_to_spoke" {
  description = "The half of the peering in the hub: its ID, the network it is in and the network it points to."
  value = {
    id                        = azurerm_virtual_network_peering.hub_to_spoke.id
    virtual_network_name      = azurerm_virtual_network_peering.hub_to_spoke.virtual_network_name
    remote_virtual_network_id = azurerm_virtual_network_peering.hub_to_spoke.remote_virtual_network_id
  }
}

output "spoke_to_hub" {
  description = "The half of the peering in the spoke, in the same form as `hub_to_spoke`."
  value = {
    id                        = azurerm_virtual_network_peering.spoke_to_hub.id
    virtual_network_name      = azurerm_virtual_network_peering.spoke_to_hub.virtual_network_name
    remote_virtual_network_id = azurerm_virtual_network_peering.spoke_to_hub.remote_virtual_network_id
  }
}
