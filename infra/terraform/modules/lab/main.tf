# Cloud-neutral part of the lab: the network plan, pool sizes, and the
# Linux files (cloud-init for Viggen, haproxy.cfg). No provider is used here,
# so gcp/ and aws/ can call this module too.

terraform {
  required_version = ">= 1.6"
}

locals {
  vnet_cidr = "10.20.0.0/16"

  subnets = {
    "snet-lb"    = "10.20.0.0/24" # HAProxy VM with public IP
    "snet-front" = "10.20.1.0/24" # React (later)
    "snet-app"   = "10.20.2.0/24" # Viggen scale sets blue and green
    "snet-data"  = "10.20.3.0/24" # SQL private endpoint, RabbitMQ
  }

  colors         = ["blue", "green"]
  inactive_color = var.active_color == "blue" ? "green" : "blue"

  # Active pool gets viggen_count, the other pool gets standby_count.
  pool_size = {
    for c in local.colors : c => (c == var.active_color ? var.viggen_count : var.standby_count)
  }

  viggen_cloud_init = {
    for c in local.colors : c => templatefile("${path.module}/templates/viggen-cloud-init.yaml.tftpl", {
      color     = c
      jar_url   = var.viggen_jar_url
      port      = var.viggen_port
      java_opts = var.viggen_java_opts
      env       = var.viggen_env
    })
  }

  # Base HAProxy config. A cloud-specific script fills in the server lines
  # at the markers "# SERVERS blue" and "# SERVERS green".
  haproxy_cfg = templatefile("${path.module}/templates/haproxy.cfg.tftpl", {
    active_color = var.active_color
    lb_strategy  = var.lb_strategy
    port         = var.viggen_port
  })
}
