variable "location" {
description = "Azure region"
type = string
default = "East US"
}

variable "admin_username" {
type = string
default = "azureadmin"
}

variable "admin_password" {
type = string
sensitive = true
default = "Windows@2025"
}

variable "domain_name" {
type = string
default = "test.local"
}

variable "domain_user" {
type = string
default = "azureadmin@test.local"
}

variable "domain_password" {
type = string
sensitive = true
default = "Welcome@2025"
}