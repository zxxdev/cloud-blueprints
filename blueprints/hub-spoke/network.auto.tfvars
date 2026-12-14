# The address plan of the blueprint: made-up values, read by terraform plan and terraform test.
# For your own copy, change them here, or pass your own file with -var-file=<file>, whose values
# win over these. (A terraform.tfvars would not: Terraform reads this file after it.)
#
#   10.10.0.0/22     hub       shared services, and the VPN gateway later
#   10.11.0.0/22     shop      a web shop and its database
#   10.12.0.0/22     intranet  internal pages for the office
#   192.168.10.0/24  office    on-premises, not in Azure; reached through the hub
#
# Each network is a /22 (1,024 addresses) with /24 subnets: room for four subnets now and for
# the network to grow, since a range cannot change once networks are peered.

hub = {
  address_space = "10.10.0.0/22"
  subnets = {
    # Kept free for a VPN gateway (/27 is the smallest Azure recommends).
    GatewaySubnet = { address_prefix = "10.10.0.0/27" }
    # Shared services: DNS forwarders, a jump host, the appliance if there is one.
    shared = { address_prefix = "10.10.1.0/24" }
  }
  # The private IP of a firewall or router in the shared subnet. The blueprint does not create
  # one (see docs/adr/0004); set this once it exists and the spokes route through it.
  appliance_ip = null
}

spokes = {
  shop = {
    address_space = "10.11.0.0/22"
    subnets = {
      app = {
        address_prefix = "10.11.0.0/24"
        security_rules = [{
          name                    = "allow-https-from-office"
          description             = "Staff reach the shop's admin pages from the office, over the VPN in the hub."
          priority                = 100
          direction               = "Inbound"
          access                  = "Allow"
          protocol                = "Tcp"
          source_address_prefixes = ["192.168.10.0/24"]
          destination_port_ranges = ["443"]
        }]
      }
      data = {
        address_prefix = "10.11.1.0/24"
        security_rules = [
          {
            name                    = "allow-postgres-from-app"
            description             = "Only the app subnet talks to the database."
            priority                = 100
            direction               = "Inbound"
            access                  = "Allow"
            protocol                = "Tcp"
            source_address_prefixes = ["10.11.0.0/24"]
            destination_port_ranges = ["5432"]
          },
          {
            name                    = "deny-other-network-traffic"
            description             = "Azure's default rules let the whole virtual network in; the data subnet takes only what is allowed above."
            priority                = 4000
            direction               = "Inbound"
            access                  = "Deny"
            protocol                = "*"
            source_address_prefixes = ["VirtualNetwork"]
            destination_port_ranges = ["*"]
          },
        ]
      }
    }
  }

  intranet = {
    address_space = "10.12.0.0/22"
    subnets = {
      app = {
        address_prefix = "10.12.0.0/24"
        security_rules = [{
          name                    = "allow-https-from-office"
          description             = "The intranet is for the office only."
          priority                = 100
          direction               = "Inbound"
          access                  = "Allow"
          protocol                = "Tcp"
          source_address_prefixes = ["192.168.10.0/24"]
          destination_port_ranges = ["443"]
        }]
      }
    }
  }
}

on_premises_ranges = ["192.168.10.0/24"]
