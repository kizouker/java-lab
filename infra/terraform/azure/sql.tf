# Azure SQL serverless, smallest tier, reachable only through a private
# endpoint in snet-data (PL-REQ-003). Public access is off.

resource "azurerm_mssql_server" "lab" {
  name                          = "sql-perflab-${local.suffix}"
  location                      = azurerm_resource_group.lab.location
  resource_group_name           = azurerm_resource_group.lab.name
  version                       = "12.0"
  administrator_login           = var.sql_admin_login
  administrator_login_password  = var.sql_admin_password
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false
  tags                          = var.tags

  # Optional: the signed-in identity (az login) also becomes Entra ID admin.
  dynamic "azuread_administrator" {
    for_each = var.sql_entra_admin_login == null ? [] : [var.sql_entra_admin_login]
    content {
      login_username = azuread_administrator.value
      object_id      = data.azurerm_client_config.current.object_id
      tenant_id      = data.azurerm_client_config.current.tenant_id
    }
  }
}

resource "azurerm_mssql_database" "viggen" {
  name                        = "sqldb-viggen"
  server_id                   = azurerm_mssql_server.lab.id
  sku_name                    = "GP_S_Gen5_1" # serverless, 1 vCore max
  min_capacity                = 0.5
  auto_pause_delay_in_minutes = var.sql_auto_pause_minutes
  max_size_gb                 = 5
  storage_account_type        = "Local"
  zone_redundant              = false
  tags                        = var.tags
}

resource "azurerm_private_dns_zone" "sql" {
  name                = "privatelink.database.windows.net"
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "sql" {
  name                  = "link-vnet-perflab"
  resource_group_name   = azurerm_resource_group.lab.name
  private_dns_zone_name = azurerm_private_dns_zone.sql.name
  virtual_network_id    = azurerm_virtual_network.lab.id
  tags                  = var.tags
}

resource "azurerm_private_endpoint" "sql" {
  name                = "pe-sql-perflab"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  subnet_id           = azurerm_subnet.lab["snet-data"].id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-sql-perflab"
    private_connection_resource_id = azurerm_mssql_server.lab.id
    subresource_names              = ["sqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "sql"
    private_dns_zone_ids = [azurerm_private_dns_zone.sql.id]
  }
}
