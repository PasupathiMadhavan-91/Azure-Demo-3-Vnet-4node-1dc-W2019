variable "resource_group_name" {
  type = string
  default = "RG-ILB"
}

variable "location" {
  type = string
}

variable "lb_name" {
  type = string
}

variable "frontend_ip_name" {
  type = string
}

variable "backend_pool_name" {
  type = string
}

variable "vnet_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "frontend_private_ip" {
  description = "Optional static private IP for the LB frontend; null for dynamic"
  type        = string
  default     = null
}

variable "backend_ip_addresses" {
  # Expecting a map(string) -> IP address; you’re passing module.*.vm_private_ips
  description = "Map of backend VM names to their private IP addresses"
  type        = map(string)
}

variable "probe_port" {
  type    = number
  default = 59999
}

variable "lb_port" {
  type    = number
  default = 3343
}

variable "protocol" {
  type    = string
  default = "Tcp"
}
