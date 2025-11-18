########################################
# 1) DOMAIN CONTROLLER VNET + VM
########################################

resource "azurerm_resource_group" "rg_dc" {
  name     = "RG-DomainControler"
  location = var.location
}

resource "azurerm_virtual_network" "vnet_dcmgmt" {
  name                = "VNET-DCMGMT"
  address_space       = ["172.16.25.0/24"]
  location            = azurerm_resource_group.rg_dc.location
  resource_group_name = azurerm_resource_group.rg_dc.name
}

resource "azurerm_subnet" "subnet_vm" {
  name                 = "vm-subnet"
  resource_group_name  = azurerm_resource_group.rg_dc.name
  virtual_network_name = azurerm_virtual_network.vnet_dcmgmt.name
  address_prefixes     = ["172.16.25.0/25"]
}

resource "azurerm_subnet" "subnet_bastion" {
  name                 = "AzureBastionSubnet"
  resource_group_name  = azurerm_resource_group.rg_dc.name
  virtual_network_name = azurerm_virtual_network.vnet_dcmgmt.name
  address_prefixes     = ["172.16.25.128/27"]
}

resource "azurerm_network_interface" "nic_vmdc01" {
  name                = "VMDC01-nic"
  location            = azurerm_resource_group.rg_dc.location
  resource_group_name = azurerm_resource_group.rg_dc.name

  dns_servers = ["172.16.25.10"]  # DC uses itself as DNS

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.subnet_vm.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "172.16.25.10"
  }
}
resource "azurerm_public_ip" "bastion_pip" {
  name                = "pip-bastion"
  location            = azurerm_resource_group.rg_dc.location
  resource_group_name = azurerm_resource_group.rg_dc.name
  allocation_method   = "Static"
  sku                 = "Standard"
}
resource "azurerm_bastion_host" "bastion" {
  name                = "bastion-dcmgmt"
  location            = azurerm_resource_group.rg_dc.location
  resource_group_name = azurerm_resource_group.rg_dc.name

  sku = "Standard"

  ip_configuration {
    name                 = "configuration"
    subnet_id            = azurerm_subnet.subnet_bastion.id
    public_ip_address_id = azurerm_public_ip.bastion_pip.id
  }
}

resource "azurerm_windows_virtual_machine" "vmdc01" {
  name                = "VMDC01"
  resource_group_name = azurerm_resource_group.rg_dc.name
  location            = azurerm_resource_group.rg_dc.location
  size                = "Standard_DS2_v2"

  admin_username = "azureadmin"
  admin_password = "Windows@2025"

  network_interface_ids = [
    azurerm_network_interface.nic_vmdc01.id
  ]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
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

resource "azurerm_virtual_machine_extension" "vmdc01_dc_promotion" {
  name               = "VMDC01-dc-promotion"
  virtual_machine_id = azurerm_windows_virtual_machine.vmdc01.id

  publisher            = "Microsoft.Compute"
  type                 = "CustomScriptExtension"
  type_handler_version = "1.10"

  settings = jsonencode({
    commandToExecute = "powershell -ExecutionPolicy Unrestricted -Command \"$dsrmPass = ConvertTo-SecureString 'Windows@2025' -AsPlainText -Force; Install-WindowsFeature AD-Domain-Services -IncludeManagementTools; Install-ADDSForest -DomainName 'test.local' -SafeModeAdministratorPassword $dsrmPass -InstallDNS:$true -Force -Confirm:$false\""
  })
}

########################################
# 2) PRIMARY VNET + VMs
########################################

module "primary_network" {
  source              = "./modules/network"
  resource_group_name = "RG-Primary"
  location            = var.location

  vnet_name       = "VNET-Primary"
  address_space   = ["172.16.31.0/24"]
  subnet_name     = "vm-subnet"
  subnet_prefixes = ["172.16.31.0/25"]
}

module "primary_vms" {
  source = "./modules/windows_vm"

  resource_group_name = module.primary_network.resource_group_name
  location            = var.location

  subnet_id      = module.primary_network.subnet_id
  vm_names       = ["PVM01", "PVM02"]
  admin_username = var.admin_username
  admin_password = var.admin_password

  vm_size      = "Standard_DS2_v2"
  os_disk_type = "StandardSSD_LRS"

  install_failover_cluster_features = true

  shared_data_disks = [
    {
      name    = "primary-data-disk1"
      size_gb = 32
      sku     = "StandardSSD_ZRS"
      lun     = 0
    },
    {
      name    = "primary-data-disk2"
      size_gb = 32
      sku     = "StandardSSD_ZRS"
      lun     = 1
    },
    {
      name    = "primary-log-disk"
      size_gb = 16
      sku     = "StandardSSD_ZRS"
      lun     = 2
    }
  ]

  domain_name     = var.domain_name
  domain_user     = var.domain_user
  domain_password = var.domain_password

  dns_servers = ["172.16.25.10"]

  depends_on = [
    azurerm_virtual_machine_extension.vmdc01_dc_promotion
  ]
}

########################################
# 3) SECONDARY VNET + VMs
########################################

module "secondary_network" {
  source              = "./modules/network"
  resource_group_name = "RG-Secondary"
  location            = var.location

  vnet_name       = "VNET-Secondary"
  address_space   = ["172.16.36.0/24"]
  subnet_name     = "vm-subnet"
  subnet_prefixes = ["172.16.36.0/25"]
}

module "secondary_vms" {
  source = "./modules/windows_vm"

  resource_group_name = module.secondary_network.resource_group_name
  location            = var.location

  subnet_id      = module.secondary_network.subnet_id
  vm_names       = ["SVM01", "SVM02"]
  admin_username = var.admin_username
  admin_password = var.admin_password

  vm_size      = "Standard_DS2_v2"
  os_disk_type = "StandardSSD_LRS"

  install_failover_cluster_features = true

  shared_data_disks = [
    {
      name    = "secondary-data-disk1"
      size_gb = 32
      sku     = "StandardSSD_ZRS"
      lun     = 0
    },
    {
      name    = "secondary-data-disk2"
      size_gb = 32
      sku     = "StandardSSD_ZRS"
      lun     = 1
    },
    {
      name    = "secondary-log-disk"
      size_gb = 16
      sku     = "StandardSSD_ZRS"
      lun     = 2
    }
  ]

  domain_name     = var.domain_name
  domain_user     = var.domain_user
  domain_password = var.domain_password

  dns_servers = ["172.16.25.10"]

  depends_on = [
    azurerm_virtual_machine_extension.vmdc01_dc_promotion
  ]
}

########################################
# 4) VNET PEERING
########################################

resource "azurerm_virtual_network_peering" "dc_to_primary" {
  name                      = "dc-to-primary"
  resource_group_name       = azurerm_resource_group.rg_dc.name
  virtual_network_name      = azurerm_virtual_network.vnet_dcmgmt.name
  remote_virtual_network_id = module.primary_network.vnet_id

  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
  allow_virtual_network_access = true
}

resource "azurerm_virtual_network_peering" "primary_to_dc" {
  name                      = "primary-to-dc"
  resource_group_name       = module.primary_network.resource_group_name
  virtual_network_name      = "VNET-Primary"
  remote_virtual_network_id = azurerm_virtual_network.vnet_dcmgmt.id

  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
  allow_virtual_network_access = true
}

resource "azurerm_virtual_network_peering" "dc_to_secondary" {
  name                      = "dc-to-secondary"
  resource_group_name       = azurerm_resource_group.rg_dc.name
  virtual_network_name      = azurerm_virtual_network.vnet_dcmgmt.name
  remote_virtual_network_id = module.secondary_network.vnet_id

  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
  allow_virtual_network_access = true
}

resource "azurerm_virtual_network_peering" "secondary_to_dc" {
  name                      = "secondary-to-dc"
  resource_group_name       = module.secondary_network.resource_group_name
  virtual_network_name      = "VNET-Secondary"
  remote_virtual_network_id = azurerm_virtual_network.vnet_dcmgmt.id

  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
  allow_virtual_network_access = true
}

resource "azurerm_virtual_network_peering" "primary_to_secondary" {
  name                      = "primary-to-secondary"
  resource_group_name       = module.primary_network.resource_group_name
  virtual_network_name      = "VNET-Primary"
  remote_virtual_network_id = module.secondary_network.vnet_id

  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
  allow_virtual_network_access = true
}

resource "azurerm_virtual_network_peering" "secondary_to_primary" {
  name                      = "secondary-to-primary"
  resource_group_name       = module.secondary_network.resource_group_name
  virtual_network_name      = "VNET-Secondary"
  remote_virtual_network_id = module.primary_network.vnet_id

  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
  allow_virtual_network_access = true
}

########################################
# 5) LOAD BALANCERS (PRIMARY + SECONDARY)
########################################

module "primary_lb" {
  source = "./modules/lb"

  resource_group_name = module.primary_network.resource_group_name
  location            = var.location

  lb_name              = "lb-primary"
  frontend_ip_name     = "fe-primary"
  backend_pool_name    = "be-primary"
  vnet_id              = module.primary_network.vnet_id
  subnet_id            = module.primary_network.subnet_id
  frontend_private_ip  = "172.16.31.100"

  # Use private IPs from primary VMs
  backend_ip_addresses = module.primary_vms.vm_private_ips

  probe_port = 59999   # typical for Windows cluster health probe, you’ll configure in the cluster later
  lb_port    = 1433    # example: SQL / app port – change to what you actually need
  protocol   = "Tcp"
}

module "secondary_lb" {
  source = "./modules/lb"

  resource_group_name = module.secondary_network.resource_group_name
  location            = var.location

  lb_name              = "lb-secondary"
  frontend_ip_name     = "fe-secondary"
  backend_pool_name    = "be-secondary"
  vnet_id              = module.secondary_network.vnet_id
  subnet_id            = module.secondary_network.subnet_id
  frontend_private_ip  = "172.16.36.10" 

  # Use private IPs from secondary VMs
  backend_ip_addresses = module.secondary_vms.vm_private_ips

  probe_port = 59999
  lb_port    = 1433
  protocol   = "Tcp"
}
