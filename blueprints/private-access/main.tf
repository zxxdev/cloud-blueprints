data "azurerm_client_config" "current" {}

locals {
  # Storage accounts and PostgreSQL servers get a public DNS name, so their names are taken across
  # all of Azure. Four characters from the subscription and the resource group keep them apart
  # from other people's, and stay the same on every plan.
  unique = substr(sha256("${data.azurerm_client_config.current.subscription_id}/${module.resource_group.name}"), 0, 4)

  # 3 to 24 lowercase letters and digits, without hyphens: st + workload, environment and region.
  storage_account_name = "st${substr(replace(module.resource_group.name_suffix, "-", ""), 0, 18)}${local.unique}"

  # The zone Azure's DNS uses for each service's private address: the names are fixed by Azure.
  private_dns_zones = {
    blob = "privatelink.blob.core.windows.net"
    psql = "privatelink.postgres.database.azure.com"
  }

  # What each private endpoint reaches. The key names the endpoint and picks its zone.
  services = {
    blob = { resource_id = azurerm_storage_account.this.id, subresource = "blob" }
    psql = { resource_id = azurerm_postgresql_flexible_server.this.id, subresource = "postgresqlServer" }
  }

  # Whether each service answers from the internet, as Terraform will set it. The output
  # public_network_access refuses the plan when any of them is not "Disabled".
  public_network_access = {
    storage  = azurerm_storage_account.this.public_network_access
    database = azurerm_postgresql_flexible_server.this.public_network_access_enabled == false ? "Disabled" : "Enabled"
  }
}

module "resource_group" {
  source = "../../modules/resource-group"

  workload    = var.workload
  environment = var.environment
  location    = var.location
  owner       = var.owner
  tags        = var.tags
}

module "network" {
  source = "../../modules/virtual-network"

  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  name_suffix         = module.resource_group.name_suffix
  address_space       = var.network.address_space
  subnets             = var.network.subnets
  tags                = module.resource_group.tags
}

resource "azurerm_storage_account" "this" {
  name                     = local.storage_account_name
  resource_group_name      = module.resource_group.name
  location                 = module.resource_group.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = var.storage_replication

  # Reached only through its private endpoint: no public address answers, whatever the rules.
  public_network_access = "Disabled"
  network_rules {
    default_action = "Deny"
    # Azure's own services (backup, monitoring) still reach the account as trusted services.
    bypass = ["AzureServices"]
  }

  # Nobody signs in with the account keys or anonymously: only with Entra ID and a role.
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false

  https_traffic_only_enabled       = true
  min_tls_version                  = "TLS1_2"
  cross_tenant_replication_enabled = false
  # Encrypted twice, at the service and the infrastructure level. Free, and only settable at creation.
  infrastructure_encryption_enabled = true

  # Holds the data: a plan that would delete it stops instead. Remove this on purpose to delete it.
  lifecycle {
    prevent_destroy = true
  }

  tags = module.resource_group.tags
}

resource "azurerm_postgresql_flexible_server" "this" {
  name                = "psql-${module.resource_group.name_suffix}-${local.unique}"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location

  # The smallest size: burstable, one vCore. Enough for a small shop; the cost estimate (CL-06
  # in the roadmap) compares it with the general-purpose sizes.
  version               = "17"
  sku_name              = "B_Standard_B1ms"
  storage_mb            = 32768
  backup_retention_days = 7

  # Reached only through its private endpoint.
  public_network_access_enabled = false

  # Entra ID only: the server has no administrator password, so none is in the code or the state.
  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = data.azurerm_client_config.current.tenant_id
  }

  # Azure picks the availability zone when it is not set, and moves it on failover: keep the
  # plan from trying to move it back.
  lifecycle {
    ignore_changes = [zone]
    # Holds the data: a plan that would delete it stops instead.
    prevent_destroy = true
  }

  tags = module.resource_group.tags
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "this" {
  server_name         = azurerm_postgresql_flexible_server.this.name
  resource_group_name = module.resource_group.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  object_id           = var.database_admin.object_id
  principal_name      = var.database_admin.principal_name
  principal_type      = var.database_admin.principal_type
}

module "private_dns_zones" {
  source   = "../../modules/private-dns-zone"
  for_each = local.private_dns_zones

  name                = each.value
  resource_group_name = module.resource_group.name
  linked_networks     = merge({ (var.workload) = module.network.id }, var.linked_networks)
  tags                = module.resource_group.tags
}

module "private_endpoints" {
  source   = "../../modules/private-endpoint"
  for_each = local.services

  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  name_suffix         = module.resource_group.name_suffix
  service             = each.key
  subnet_id           = module.network.subnet_ids[var.endpoint_subnet]
  resource_id         = each.value.resource_id
  subresource         = each.value.subresource
  private_dns_zone_id = module.private_dns_zones[each.key].id
  tags                = module.resource_group.tags
}

# Server log settings: who connected and disconnected, when checkpoints run, and a brake on
# clients that open connections again and again (a password guesser, a broken retry loop). The
# logs stay on the server until a diagnostic setting sends them to Log Analytics.
resource "azurerm_postgresql_flexible_server_configuration" "logs" {
  for_each = {
    log_checkpoints              = "on"
    log_connections              = "on"
    log_disconnections           = "on"
    "connection_throttle.enable" = "on"
  }

  server_id = azurerm_postgresql_flexible_server.this.id
  name      = each.key
  value     = each.value

  # Azure turns down a change to a flexible server while another one is running, so these wait
  # for the administrator to be set.
  depends_on = [azurerm_postgresql_flexible_server_active_directory_administrator.this]
}
