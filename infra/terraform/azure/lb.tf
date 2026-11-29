# HAProxy VM with a public IP in snet-lb (Q4 suggestion: own HAProxy VM, so
# every strategy works: roundrobin, leastconn, source).

resource "azurerm_public_ip" "lb" {
  name                = "pip-haproxy"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_network_interface" "lb" {
  name                = "nic-haproxy"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  ip_configuration {
    name                          = "ipconfig"
    subnet_id                     = azurerm_subnet.lab["snet-lb"].id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.lb.id
  }
}

locals {
  haproxy_cloud_init = templatefile("${path.module}/templates/haproxy-cloud-init.yaml.tftpl", {
    haproxy_cfg_b64 = base64encode(module.lab.haproxy_cfg)
    set_b64         = base64encode(module.lab.haproxy_set_script)
    discover_b64 = base64encode(templatefile("${path.module}/templates/haproxy-discover.sh.tftpl", {
      resource_group = azurerm_resource_group.lab.name
      port           = module.lab.viggen_port
    }))
  })
}

resource "azurerm_linux_virtual_machine" "lb" {
  name                  = "vm-haproxy"
  location              = azurerm_resource_group.lab.location
  resource_group_name   = azurerm_resource_group.lab.name
  size                  = var.haproxy_vm_size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.lb.id]
  custom_data           = base64encode(local.haproxy_cloud_init)
  tags                  = var.tags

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

  # Used by haproxy-discover to list the scale set NICs.
  identity {
    type = "SystemAssigned"
  }

  # active_color and lb_strategy are only the values at first boot. A new
  # custom_data would recreate the VM (downtime), so changes are ignored here.
  # Live switch: ssh to the VM and run `sudo haproxy-set green leastconn`.
  lifecycle {
    ignore_changes = [custom_data]
  }

  depends_on = [azurerm_subnet_network_security_group_association.lab]
}

# Read-only access to the lab group, so the VM can see the Viggen IPs.
resource "azurerm_role_assignment" "lb_reader" {
  scope                = azurerm_resource_group.lab.id
  role_definition_name = "Reader"
  principal_id         = azurerm_linux_virtual_machine.lb.identity[0].principal_id
}
