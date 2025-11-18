output "lb_id" {
  value = azurerm_lb.this.id
}

output "frontend_ip_config" {
  value = azurerm_lb.this.frontend_ip_configuration
}

output "backend_pool_id" {
  value = azurerm_lb_backend_address_pool.this.id
}
