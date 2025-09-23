variable "name" {
 type = string
 description = "VM name"
}

variable node_name {
 type = string
 description = "Proxmox node to create the vm on"
}

variable "ip_address" {
  type        = string
  description = "VM IPv4 address"
}

variable "gateway" {
  type        = string
  description = "Gateway for the VM"
}

variable "username" {
  type        = string
  description = "VM user account username"
}

variable "password" {
  type        = string
  description = "VM user account password"
  sensitive   = true
}

variable "dns_servers" {
 type = list(string)
 default = ["8.8.8.8","1.1.1.1"]
}

variable "vendor_data_file_id" {
  type        = string
  description = "Cloud-init vendor data file ID"
}

variable "datastore_id" {
  type        = string
  description = "Proxmox datastore ID"
}

variable "import_from" {
  type        = string
  description = "Cloud image source ID"
}

variable "cpu_cores" {
  type        = number
  default     = 2
}

variable "memory" {
  type        = number
  default     = 2048
}

variable "disk_size" {
   type = number 
   default = 30
}
