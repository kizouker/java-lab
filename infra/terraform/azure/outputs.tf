output "lb_public_ip" {
  description = "Public IP of the HAProxy load balancer."
  value       = azurerm_public_ip.lb.ip_address
}

output "health_url" {
  description = "Health check through the load balancer."
  value       = "http://${azurerm_public_ip.lb.ip_address}/actuator/health"
}

output "sql_fqdn" {
  description = "Azure SQL server name (resolves to the private endpoint inside the VNet)."
  value       = azurerm_mssql_server.lab.fully_qualified_domain_name
}

output "resource_group_name" {
  description = "The lab resource group."
  value       = azurerm_resource_group.lab.name
}

output "pool_size" {
  description = "Viggen servers per color."
  value       = module.lab.pool_size
}
