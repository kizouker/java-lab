# Two Viggen scale sets: blue and green (PL-REQ-020).
# Active color gets viggen_count servers, the other gets standby_count (PL-REQ-011).
# Changing viggen_count only changes the instance count, nothing else.

resource "azurerm_linux_virtual_machine_scale_set" "viggen" {
  for_each = toset(module.lab.colors)

  name                 = "vmss-viggen-${each.key}"
  location             = azurerm_resource_group.lab.location
  resource_group_name  = azurerm_resource_group.lab.name
  sku                  = var.viggen_vm_size
  instances            = module.lab.pool_size[each.key]
  admin_username       = var.admin_username
  computer_name_prefix = "viggen-${each.key}-"
  upgrade_mode         = "Manual"
  overprovision        = false
  custom_data          = base64encode(module.lab.viggen_cloud_init[each.key])
  tags                 = merge(var.tags, { color = each.key })

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  network_interface {
    name    = "nic-viggen-${each.key}"
    primary = true

    ip_configuration {
      name      = "ipconfig"
      primary   = true
      subnet_id = azurerm_subnet.lab["snet-app"].id
    }
  }

  # Lets Viggen use Entra ID auth to Azure SQL later (no password on the VM).
  identity {
    type = "SystemAssigned"
  }

  depends_on = [azurerm_subnet_network_security_group_association.lab]
}
