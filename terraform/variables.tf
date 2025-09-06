# --------------------
# VM1 Variables
# --------------------
variable "vm1_name" {
  description = "Name of VM1"
  type        = string
}

variable "vm1_node_name" {
  description = "Node name for VM1"
  type        = string
}

variable "vm1_ip" {
  description = "IP address of VM1"
  type        = string
}

variable "vm1_gateway" {
  description = "Gateway for VM1"
  type        = string
}

variable "vm1_username" {
  description = "Username for VM1"
  type        = string
}

variable "vm1_password" {
  description = "Password for VM1"
  type        = string
  sensitive   = true
}

variable "vm1_dns" {
  description = "DNS servers for VM1"
  type        = list(string)
}

variable "vm1_datastore_id" {
  description = "Datastore ID for VM1"
  type        = string
}

variable "vm1_cpu_core" {
  description = "CPU cores for VM1"
  type        = number
}

variable "vm1_memory" {
  description = "Memory (MB) for VM1"
  type        = number
}

# --------------------
# VM2 Variables
# --------------------
variable "vm2_name" {
  description = "Name of VM2"
  type        = string
}

variable "vm2_node_name" {
  description = "Node name for VM2"
  type        = string
}

variable "vm2_ip" {
  description = "IP address of VM2"
  type        = string
}

variable "vm2_gateway" {
  description = "Gateway for VM2"
  type        = string
}

variable "vm2_username" {
  description = "Username for VM2"
  type        = string
}

variable "vm2_password" {
  description = "Password for VM2"
  type        = string
  sensitive   = true
}

variable "vm2_dns" {
  description = "DNS servers for VM2"
  type        = list(string)
}

variable "vm2_datastore_id" {
  description = "Datastore ID for VM2"
  type        = string
}

variable "vm2_cpu_core" {
  description = "CPU cores for VM2"
  type        = number
}

variable "vm2_memory" {
  description = "Memory (MB) for VM2"
  type        = number
}
