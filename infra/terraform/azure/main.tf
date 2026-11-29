data "azurerm_client_config" "current" {}

# Cloud-neutral plan: subnets, pool sizes, cloud-init, haproxy.cfg.
module "lab" {
  source = "../modules/lab"

  viggen_count   = var.viggen_count
  active_color   = var.active_color
  lb_strategy    = var.lb_strategy
  standby_count  = var.standby_count
  viggen_jar_url = var.viggen_jar_url

  # No password here: this ends up in VM user data.
  viggen_env = {
    SPRING_DATASOURCE_URL = "jdbc:sqlserver://${azurerm_mssql_server.lab.fully_qualified_domain_name}:1433;database=${azurerm_mssql_database.viggen.name};encrypt=true"
  }
}

locals {
  # Short stable suffix for globally unique names (SQL server).
  suffix = substr(md5("${data.azurerm_client_config.current.subscription_id}/${var.resource_group_name}"), 0, 6)
}

resource "azurerm_resource_group" "lab" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}
