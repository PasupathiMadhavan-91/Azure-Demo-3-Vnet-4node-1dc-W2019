resource "azurerm_lb" "this" {
  name                = var.lb_name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                          = var.frontend_ip_name
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = var.frontend_private_ip == null ? "Dynamic" : "Static"
    private_ip_address            = var.frontend_private_ip
  }
}

resource "azurerm_lb_backend_address_pool" "this" {
  name                = var.backend_pool_name
  loadbalancer_id     = azurerm_lb.this.id
}

# Health probe (cluster will listen on this port)
resource "azurerm_lb_probe" "this" {
  name                = "${var.lb_name}-probe"
  loadbalancer_id     = azurerm_lb.this.id
  protocol            = "Tcp"
  port                = var.probe_port
  interval_in_seconds = 5
  number_of_probes    = 2
}

# LB rule for your app/SQL/whatever
resource "azurerm_lb_rule" "this" {
  name                           = "${var.lb_name}-rule"
  loadbalancer_id                = azurerm_lb.this.id
  protocol                       = var.protocol
  frontend_port                  = var.lb_port
  backend_port                   = var.lb_port
  frontend_ip_configuration_name = var.frontend_ip_name
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.this.id]
  probe_id                       = azurerm_lb_probe.this.id
}
 
# Backend pool members (IP-based – works nicely with your vm_private_ips output)
resource "azurerm_lb_backend_address_pool_address" "backend" {
  for_each = var.backend_ip_addresses

  name                    = each.key
  backend_address_pool_id = azurerm_lb_backend_address_pool.this.id
  virtual_network_id      = var.vnet_id
  ip_address              = each.value
}
