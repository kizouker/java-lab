output "vnet_cidr" {
  description = "Address space of the lab network."
  value       = local.vnet_cidr
}

output "subnets" {
  description = "Subnet name to CIDR."
  value       = local.subnets
}

output "colors" {
  description = "The two pool colors."
  value       = local.colors
}

output "inactive_color" {
  description = "The pool that gets no traffic."
  value       = local.inactive_color
}

output "pool_size" {
  description = "Servers per color."
  value       = local.pool_size
}

output "viggen_cloud_init" {
  description = "cloud-init user data per color."
  value       = local.viggen_cloud_init
}

output "haproxy_cfg" {
  description = "Base haproxy.cfg with server markers."
  value       = local.haproxy_cfg
}

output "viggen_port" {
  description = "Port Viggen listens on."
  value       = var.viggen_port
}

output "haproxy_set_script" {
  description = "Shell script for a live switch of color and strategy on the HAProxy VM."
  value       = file("${path.module}/templates/haproxy-set.sh")
}
