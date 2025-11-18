variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "vm_names" {
  description = "List of VM names to create"
  type        = list(string)
}

variable "admin_username" {
  type = string
}

variable "admin_password" {
  type      = string
  sensitive = true
}

variable "vm_size" {
  type    = string
  default = "Standard_DS2_v2"
}

variable "os_disk_type" {
  type    = string
  default = "StandardSSD_LRS"
}

variable "install_failover_cluster_features" {
  type    = bool
  default = false
}

variable "shared_data_disks" {
  description = "Shared data/log disks to create and attach to all VMs in this module"
  type = list(object({
    name    = string
    size_gb = number
    sku     = string
    lun     = number
  }))
  default = []
}

variable "dns_servers" {
  description = "Custom DNS servers to apply to NICs"
  type        = list(string)
  default     = []
}

variable "domain_name" {
  type = string
}

variable "domain_user" {
  type = string
}

variable "domain_password" {
  type      = string
  sensitive = true
}
