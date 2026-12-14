# A peering in Azure has two halves, one in each network, and traffic only flows once both
# exist. This module always creates the two together, so a spoke can never end up peered in one
# direction only. Peering is not transitive: two spokes peered with the same hub do not reach
# each other through it unless an appliance in the hub forwards the traffic.

resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                      = "peer-${var.hub.name}-to-${var.spoke.name}"
  resource_group_name       = var.hub.resource_group_name
  virtual_network_name      = var.hub.name
  remote_virtual_network_id = var.spoke.id

  allow_virtual_network_access = true
  # Traffic that reaches the hub from a spoke is the spoke's own, never forwarded.
  allow_forwarded_traffic = false
  # The hub lends its gateway; the spoke side has to ask for it (use_remote_gateways).
  allow_gateway_transit = var.use_hub_gateway
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                      = "peer-${var.spoke.name}-to-${var.hub.name}"
  resource_group_name       = var.spoke.resource_group_name
  virtual_network_name      = var.spoke.name
  remote_virtual_network_id = var.hub.id

  allow_virtual_network_access = true
  # An appliance in the hub (a firewall, a router) passes on traffic that did not start in the
  # hub, such as the reply from another spoke; the spoke must accept it.
  allow_forwarded_traffic = true
  use_remote_gateways     = var.use_hub_gateway

  # Created after the hub's half: Azure only lets the spoke use the hub's gateway once the hub's
  # half allows it, and changes to two peerings of one network at once can clash.
  depends_on = [azurerm_virtual_network_peering.hub_to_spoke]
}
