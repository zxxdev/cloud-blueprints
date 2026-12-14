variable "hub" {
  description = "The hub network: its resource ID, name and resource group, as the virtual-network module gives them."
  type = object({
    id                  = string
    name                = string
    resource_group_name = string
  })
  nullable = false
}

variable "spoke" {
  description = "The spoke network, in the same form as `hub`."
  type = object({
    id                  = string
    name                = string
    resource_group_name = string
  })
  nullable = false

  validation {
    condition     = var.spoke.id != var.hub.id
    error_message = "hub and spoke must be two different networks."
  }
}

variable "use_hub_gateway" {
  description = "Let the spoke use the VPN or ExpressRoute gateway in the hub to reach the office. Turn it on only once the hub has a gateway: Azure refuses the peering before that."
  type        = bool
  default     = false
  nullable    = false
}
