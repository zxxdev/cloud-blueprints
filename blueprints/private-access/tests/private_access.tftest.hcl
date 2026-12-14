# Tests for the private-access blueprint, with the values of network.auto.tfvars and
# database.auto.tfvars unless a run says otherwise. The azurerm provider is mocked: nothing
# reaches Azure and no credentials are needed. Run with: terraform test (from
# blueprints/private-access).

# The modules check that the IDs they are given look like Azure IDs, so the mock returns made-up
# IDs of the right shape. The app subnet and each DNS zone get their own (override_resource below),
# so the tests can follow which subnet each endpoint is in and which zone it writes in.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      subscription_id = "00000000-0000-0000-0000-000000000000"
      tenant_id       = "00000000-0000-0000-0000-0000000000f0"
    }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-orders-prod-weu" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-orders-prod-weu/subnets/snet-endpoints" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/networkSecurityGroups/nsg-test" }
  }
  mock_resource "azurerm_storage_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Storage/storageAccounts/sttest" }
  }
  mock_resource "azurerm_postgresql_flexible_server" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.DBforPostgreSQL/flexibleServers/psql-test" }
  }
}

override_resource {
  target = module.network.azurerm_subnet.this["app"]
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-orders-prod-weu/subnets/snet-app" }
}

override_resource {
  target = module.private_dns_zones["blob"].azurerm_private_dns_zone.this
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net" }
}

override_resource {
  target = module.private_dns_zones["psql"].azurerm_private_dns_zone.this
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-orders-prod-weu/providers/Microsoft.Network/privateDnsZones/privatelink.postgres.database.azure.com" }
}

run "nothing_is_reachable_from_the_internet" {
  command = plan

  assert {
    condition     = output.public_network_access == { storage = "Disabled", database = "Disabled" }
    error_message = "Neither the storage account nor the database should answer from the internet."
  }

  assert {
    condition = (
      azurerm_storage_account.this.shared_access_key_enabled == false &&
      azurerm_storage_account.this.allow_nested_items_to_be_public == false &&
      one(azurerm_storage_account.this.network_rules).default_action == "Deny"
    )
    error_message = "The storage account should take no account keys, no anonymous reads and no traffic its rules do not allow."
  }
}

run "database_takes_no_passwords" {
  command = plan

  assert {
    condition = (
      one(azurerm_postgresql_flexible_server.this.authentication).password_auth_enabled == false &&
      one(azurerm_postgresql_flexible_server.this.authentication).active_directory_auth_enabled == true &&
      azurerm_postgresql_flexible_server.this.administrator_password == null
    )
    error_message = "The database should take Entra ID sign-ins only, with no administrator password."
  }

  assert {
    condition = (
      azurerm_postgresql_flexible_server_active_directory_administrator.this.object_id == var.database_admin.object_id &&
      azurerm_postgresql_flexible_server_active_directory_administrator.this.principal_type == "Group"
    )
    error_message = "The database should be administered by the Entra ID group in database_admin."
  }
}

run "every_service_has_a_private_endpoint" {
  # apply, so the mocked resources have IDs to compare with.
  command = apply

  assert {
    condition = (
      output.private_endpoints["blob"].resource_id == output.storage_account.id &&
      output.private_endpoints["blob"].subresource == "blob" &&
      output.private_endpoints["psql"].resource_id == output.database.id &&
      output.private_endpoints["psql"].subresource == "postgresqlServer"
    )
    error_message = "The storage account's blobs and the database should each have a private endpoint."
  }

  assert {
    condition     = alltrue([for endpoint in values(output.private_endpoints) : endpoint.subnet_id == output.network.subnet_ids["endpoints"]])
    error_message = "Every private endpoint should be in the endpoint subnet, behind its security rules."
  }
}

run "every_endpoint_writes_in_its_own_zone" {
  command = apply

  assert {
    condition = (
      output.private_dns_zones["blob"].name == "privatelink.blob.core.windows.net" &&
      output.private_dns_zones["psql"].name == "privatelink.postgres.database.azure.com"
    )
    error_message = "The zones should have the names Azure's DNS uses for blobs and for PostgreSQL."
  }

  assert {
    condition = alltrue([
      for name, endpoint in output.private_endpoints :
      one(endpoint.private_dns_zone_ids) == output.private_dns_zones[name].id
    ])
    error_message = "Each private endpoint should write its address in the zone of its own service."
  }
}

run "zones_are_linked_to_the_workload_network" {
  command = apply

  assert {
    condition     = alltrue([for zone in values(output.private_dns_zones) : zone.linked_network_ids == { orders = output.network.id }])
    error_message = "Both zones should be linked to the workload's network, or its names resolve to public addresses."
  }
}

run "zones_are_also_linked_to_the_hub" {
  command = apply

  variables {
    linked_networks = {
      hub = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-prod-weu/providers/Microsoft.Network/virtualNetworks/vnet-hub-prod-weu"
    }
  }

  assert {
    condition = alltrue([
      for zone in values(output.private_dns_zones) :
      zone.linked_network_ids == { orders = output.network.id, hub = var.linked_networks["hub"] }
    ])
    error_message = "Both zones should also be linked to every network in linked_networks."
  }
}

run "global_names_fit_azure_rules" {
  command = plan

  assert {
    condition     = can(regex("^stordersprodweu[0-9a-f]{4}$", output.storage_account.name))
    error_message = "The storage account name should be st, the workload, environment and region, and four characters that keep it unique."
  }

  assert {
    condition     = can(regex("^psql-orders-prod-weu-[0-9a-f]{4}$", output.database.name))
    error_message = "The database server name should follow the convention, with the same four characters."
  }
}

run "long_workload_still_gives_a_valid_storage_name" {
  command = plan

  variables {
    workload = "abcdefghijklmnop"
  }

  assert {
    condition     = can(regex("^[a-z0-9]{3,24}$", output.storage_account.name))
    error_message = "A storage account name must be 3 to 24 lowercase letters and digits, whatever the workload's name."
  }
}

run "endpoint_subnet_that_does_not_exist_is_rejected" {
  command = plan

  variables {
    endpoint_subnet = "private"
  }

  expect_failures = [var.endpoint_subnet]
}

run "database_admin_that_is_not_an_object_id_is_rejected" {
  command = plan

  variables {
    database_admin = {
      object_id      = "orders-db-admins"
      principal_name = "orders-db-admins"
    }
  }

  expect_failures = [var.database_admin]
}

run "database_log_settings_are_on" {
  command = plan

  assert {
    condition = alltrue([
      for name in ["log_checkpoints", "log_connections", "log_disconnections", "connection_throttle.enable"] :
      azurerm_postgresql_flexible_server_configuration.logs[name].value == "on"
    ])
    error_message = "The database should log connections, disconnections and checkpoints, and slow down clients that reconnect in a loop."
  }
}
