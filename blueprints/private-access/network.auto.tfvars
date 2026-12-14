# The example network of the blueprint: made-up values, read by terraform plan and terraform test.
# For your own copy, change them here, or pass your own file with -var-file=<file>, whose values
# win over these. (A terraform.tfvars would not: Terraform reads this file after it.)
#
#   10.13.0.0/22  orders  the next free range in the hub-spoke address plan
#     10.13.0.0/24  app        the app that uses the storage and the database (CL-04)
#     10.13.1.0/24  endpoints  the private endpoints, one address per service

network = {
  address_space = "10.13.0.0/22"
  subnets = {
    app = { address_prefix = "10.13.0.0/24" }
    endpoints = {
      address_prefix = "10.13.1.0/24"
      security_rules = [
        {
          name                    = "allow-https-from-app"
          description             = "The app reads and writes blobs over HTTPS."
          priority                = 100
          direction               = "Inbound"
          access                  = "Allow"
          protocol                = "Tcp"
          source_address_prefixes = ["10.13.0.0/24"]
          destination_port_ranges = ["443"]
        },
        {
          name                    = "allow-postgres-from-app"
          description             = "The app talks to the database."
          priority                = 110
          direction               = "Inbound"
          access                  = "Allow"
          protocol                = "Tcp"
          source_address_prefixes = ["10.13.0.0/24"]
          destination_port_ranges = ["5432"]
        },
        {
          name                    = "deny-other-network-traffic"
          description             = "Azure's default rules let the whole virtual network in; the endpoints take only what is allowed above."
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

endpoint_subnet = "endpoints"
