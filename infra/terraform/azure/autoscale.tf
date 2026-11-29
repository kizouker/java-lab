# CPU autoscale on the active pool (PL-REQ-012, T15).
# All numbers are PLACEHOLDERS until open question Q3 is answered.
# Min = viggen_count, so manual scaling (2/4/8) still sets the floor.

resource "azurerm_monitor_autoscale_setting" "viggen" {
  count = var.autoscale_enabled ? 1 : 0

  name                = "autoscale-viggen-${var.active_color}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  target_resource_id  = azurerm_linux_virtual_machine_scale_set.viggen[var.active_color].id
  tags                = var.tags

  profile {
    name = "cpu"

    capacity {
      default = var.viggen_count
      minimum = var.viggen_count
      maximum = max(var.viggen_count, var.autoscale_max)
    }

    rule {
      metric_trigger {
        metric_name        = "Percentage CPU"
        metric_resource_id = azurerm_linux_virtual_machine_scale_set.viggen[var.active_color].id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = var.autoscale_window
        time_aggregation   = "Average"
        operator           = "GreaterThan"
        threshold          = var.autoscale_cpu_out
      }

      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = var.autoscale_cooldown
      }
    }

    rule {
      metric_trigger {
        metric_name        = "Percentage CPU"
        metric_resource_id = azurerm_linux_virtual_machine_scale_set.viggen[var.active_color].id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = var.autoscale_window
        time_aggregation   = "Average"
        operator           = "LessThan"
        threshold          = var.autoscale_cpu_in
      }

      scale_action {
        direction = "Decrease"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = var.autoscale_cooldown
      }
    }
  }
}
