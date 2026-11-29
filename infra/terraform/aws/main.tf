# STUB. No AWS resources yet. Only the shared module is called, so
# `terraform validate` works and the inputs stay the same as in ../azure.
# See README.md for what each Azure part would map to.

terraform {
  required_version = ">= 1.6"
  # Later:
  # required_providers {
  #   aws = { source = "hashicorp/aws", version = "~> 5.0" }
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
  description = "What the AWS version would create (stub)."
  value = {
    network   = module.lab.subnets
    pool_size = module.lab.pool_size
    lb        = "HAProxy EC2 or ALB, strategy ${var.lb_strategy}, active ${var.active_color}"
    database  = "RDS for SQL Server (or PostgreSQL), private subnet"
  }
}
