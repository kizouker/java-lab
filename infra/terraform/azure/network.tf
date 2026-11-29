# VNet 10.20.0.0/16 with four subnets and one NSG each (PL-REQ-003).
#   snet-lb    in: 80 from Internet (HAProxy), 22 only if ssh_allowed_source is set
#   snet-front in: 80/3000 from snet-lb only
#   snet-app   in: 8080 (and 22) from snet-lb only
#   snet-data  in: 1433/5672 from snet-app only

locals {
  cidr = module.lab.subnets
}

resource "azurerm_virtual_network" "lab" {
  name                = "vnet-perflab"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  address_space       = [module.lab.vnet_cidr]
  tags                = var.tags
}

resource "azurerm_subnet" "lab" {
  for_each = local.cidr

  name                 = each.key
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = [each.value]

  # Viggen has no public IP but must reach apt and the jar URL.
  # Explicit, because new VNets default to private subnets. If this stops
  # working, add a NAT gateway (it costs money).
  default_outbound_access_enabled = true

  # Lets the NSG apply to the SQL private endpoint in snet-data.
  private_endpoint_network_policies = each.key == "snet-data" ? "Enabled" : "Disabled"
}

# ---------- snet-lb ----------
resource "azurerm_network_security_group" "lb" {
  name                = "nsg-lb"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "allow-http-in"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = var.http_allowed_source
    destination_address_prefix = local.cidr["snet-lb"]
  }

  dynamic "security_rule" {
    for_each = var.ssh_allowed_source == null ? [] : [var.ssh_allowed_source]
    content {
      name                       = "allow-ssh-in"
      priority                   = 110
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "22"
      source_address_prefix      = security_rule.value
      destination_address_prefix = local.cidr["snet-lb"]
    }
  }

  security_rule {
    name                       = "deny-all-in"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

# ---------- snet-front ----------
resource "azurerm_network_security_group" "front" {
  name                = "nsg-front"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "allow-web-from-lb"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "3000"]
    source_address_prefix      = local.cidr["snet-lb"]
    destination_address_prefix = local.cidr["snet-front"]
  }

  security_rule {
    name                       = "deny-all-in"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

# ---------- snet-app ----------
resource "azurerm_network_security_group" "app" {
  name                = "nsg-app"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "allow-viggen-from-lb"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(module.lab.viggen_port)
    source_address_prefix      = local.cidr["snet-lb"]
    destination_address_prefix = local.cidr["snet-app"]
  }

  security_rule {
    name                       = "allow-ssh-from-lb"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = local.cidr["snet-lb"]
    destination_address_prefix = local.cidr["snet-app"]
  }

  security_rule {
    name                       = "deny-all-in"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

# ---------- snet-data ----------
resource "azurerm_network_security_group" "data" {
  name                = "nsg-data"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "allow-sql-amqp-from-app"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["1433", "5672"]
    source_address_prefix      = local.cidr["snet-app"]
    destination_address_prefix = local.cidr["snet-data"]
  }

  security_rule {
    name                       = "deny-all-in"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

locals {
  nsg_ids = {
    "snet-lb"    = azurerm_network_security_group.lb.id
    "snet-front" = azurerm_network_security_group.front.id
    "snet-app"   = azurerm_network_security_group.app.id
    "snet-data"  = azurerm_network_security_group.data.id
  }
}

resource "azurerm_subnet_network_security_group_association" "lab" {
  for_each = local.nsg_ids

  subnet_id                 = azurerm_subnet.lab[each.key].id
  network_security_group_id = each.value
}
