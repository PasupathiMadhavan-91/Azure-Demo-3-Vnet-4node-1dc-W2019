output "vm_ids" {
  value = { for k, v in azurerm_windows_virtual_machine.vm : k => v.id }
}

output "vm_private_ips" {
  value = {
    for k, nic in azurerm_network_interface.nic :
    k => nic.ip_configuration[0].private_ip_address
  }
}

output "shared_disk_ids" {
  value = { for k, v in azurerm_managed_disk.shared : k => v.id }
}
