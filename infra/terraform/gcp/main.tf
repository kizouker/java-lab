# STUB. No Google resources yet. Only the shared module is called, so
# `terraform validate` works and the inputs stay the same as in ../azure.
# See README.md for what each Azure part would map to.

terraform {
  required_version = ">= 1.6"
  # Later:
  # required_providers {
  #   google = { source = "hashicorp/google", version = "~> 6.0" }
  # }
}

module "lab" {
  source = "../modules/lab"

  viggen_count   = var.viggen_count
  active_color   = var.active_color
  lb_strategy    = var.lb_strategy
  standby_count  = var.standby_count
  viggen_jar_url = var.viggen_jar_url
}

output "plan_summary" {
  description = "What the GCP version would create (stub)."
  value = {
    network   = module.lab.subnets
    pool_size = module.lab.pool_size
    lb        = "HAProxy VM or HTTP(S) LB, strategy ${var.lb_strategy}, active ${var.active_color}"
    database  = "Cloud SQL (SQL Server or PostgreSQL), private IP"
  }
}
