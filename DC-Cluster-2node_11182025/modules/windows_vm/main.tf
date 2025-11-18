locals {
  vm_map = { for name in var.vm_names : name => name }

  shared_disk_map = { for d in var.shared_data_disks : d.name => d }
}

resource "azurerm_network_interface" "nic" {
  for_each            = local.vm_map
  name                = "${each.key}-nic"
  location            = var.location
  resource_group_name = var.resource_group_name

  dns_servers = var.dns_servers

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_managed_disk" "shared" {
  for_each             = local.shared_disk_map
  name                 = each.key
  location             = var.location
  resource_group_name  = var.resource_group_name
  storage_account_type = each.value.sku
  create_option        = "Empty"
  disk_size_gb         = each.value.size_gb

  max_shares = 2
}

resource "azurerm_windows_virtual_machine" "vm" {
  for_each            = local.vm_map
  name                = each.key
  resource_group_name = var.resource_group_name
  location            = var.location
  size                = var.vm_size

  admin_username = var.admin_username
  admin_password = var.admin_password

  network_interface_ids = [
    azurerm_network_interface.nic[each.key].id
  ]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2019-Datacenter"
    version   = "latest"
  }

  automatic_updates_enabled = false
  provision_vm_agent        = true
}

# ---------- ORDERED SHARED DISK ATTACHMENT ----------

locals {
  # First VM in vm_names is treated as the "primary" node (PVM01 / SVM01)
  primary_vm_name = var.vm_names[0]

  # Any remaining VMs (PVM02 / SVM02 / etc.)
  other_vm_names = length(var.vm_names) > 1 ? slice(var.vm_names, 1, length(var.vm_names)) : []

  # Attach all shared disks to the primary VM first
  primary_disk_attachments = {
    for disk_name, disk in azurerm_managed_disk.shared :
    disk_name => {
      vm_id   = azurerm_windows_virtual_machine.vm[local.primary_vm_name].id
      disk_id = disk.id
      lun     = local.shared_disk_map[disk_name].lun
    }
  }

  # Then attach the same shared disks to all other VMs
  other_disk_attachments = {
    for combo in flatten([
      for vm_name in local.other_vm_names : [
        for disk_name, disk in azurerm_managed_disk.shared : {
          key      = "${vm_name}-${disk_name}"
          vm_name  = vm_name
          disk_id  = disk.id
          lun      = local.shared_disk_map[disk_name].lun
        }
      ]
    ]) :
    combo.key => {
      vm_id   = azurerm_windows_virtual_machine.vm[combo.vm_name].id
      disk_id = combo.disk_id
      lun     = combo.lun
    }
  }
}

# 1) Attach each shared disk to the primary VM (e.g. PVM01 / SVM01)
resource "azurerm_virtual_machine_data_disk_attachment" "shared_primary" {
  for_each = local.primary_disk_attachments

  managed_disk_id    = each.value.disk_id
  virtual_machine_id = each.value.vm_id
  lun                = each.value.lun
  caching            = "None"
}

# 2) After primary attach completes, attach shared disks to all other VMs
resource "azurerm_virtual_machine_data_disk_attachment" "shared_others" {
  for_each = local.other_disk_attachments

  managed_disk_id    = each.value.disk_id
  virtual_machine_id = each.value.vm_id
  lun                = each.value.lun
  caching            = "None"

  depends_on = [
    azurerm_virtual_machine_data_disk_attachment.shared_primary
  ]
}

# ---------- EXTENSION: CLUSTER FEATURES + DOMAIN JOIN ----------

resource "azurerm_virtual_machine_extension" "domain_join" {
  for_each = azurerm_windows_virtual_machine.vm

  name               = "${each.key}-customscript"
  virtual_machine_id = each.value.id

  publisher            = "Microsoft.Compute"
  type                 = "CustomScriptExtension"
  type_handler_version = "1.10"

  settings = jsonencode({
    commandToExecute = "powershell -ExecutionPolicy Unrestricted -Command \"Install-WindowsFeature -Name Failover-Clustering,RSAT-Clustering-Mgmt,RSAT-Clustering-PowerShell,Storage-Replica -IncludeManagementTools; $secpasswd = ConvertTo-SecureString '${var.domain_password}' -AsPlainText -Force; $mycreds = New-Object System.Management.Automation.PSCredential ('${var.domain_user}', $secpasswd); Add-Computer -DomainName '${var.domain_name}' -Credential $mycreds -Force -Restart\""
  })
}
