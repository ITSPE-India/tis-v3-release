# --------------------
# master1 Variables
# --------------------
variable "master1_name" {
  description = "Name of master1"
  type        = string
}

variable "master1_node_name" {
  description = "Node name for master1"
  type        = string
}

variable "master1_ip" {
  description = "IP address of master1"
  type        = string
}

variable "master1_gateway" {
  description = "Gateway for master1"
  type        = string
}

variable "master1_username" {
  description = "Username for master1"
  type        = string
}

variable "master1_password" {
  description = "Password for master1"
  type        = string
  sensitive   = true
}

variable "master1_dns" {
  description = "DNS servers for master1"
  type        = list(string)
}

variable "master1_datastore_id" {
  description = "Datastore ID for master1"
  type        = string
}

variable "master1_cpu_core" {
  description = "CPU cores for master1"
  type        = number
}

variable "master1_memory" {
  description = "Memory (MB) for master1"
  type        = number
}

variable "master1_storage" {
  description = "storage for master1"
  type        = number
}


# --------------------
# master2 Variables
# --------------------
variable "master2_name" {
  description = "Name of master2"
  type        = string
}

variable "master2_node_name" {
  description = "Node name for master2"
  type        = string
}

variable "master2_ip" {
  description = "IP address of master2"
  type        = string
}

variable "master2_gateway" {
  description = "Gateway for master2"
  type        = string
}

variable "master2_username" {
  description = "Username for master2"
  type        = string
}

variable "master2_password" {
  description = "Password for master2"
  type        = string
  sensitive   = true
}

variable "master2_dns" {
  description = "DNS servers for master2"
  type        = list(string)
}

variable "master2_datastore_id" {
  description = "Datastore ID for master2"
  type        = string
}

variable "master2_cpu_core" {
  description = "CPU cores for master2"
  type        = number
}

variable "master2_memory" {
  description = "Memory (MB) for master2"
  type        = number
}

variable "master2_storage" {
  description = "storage for master2"
  type        = number
}


# --------------------
# worker1 Variables
# --------------------
variable "worker1_name" {
  description = "Name of worker1"
  type        = string
}

variable "worker1_node_name" {
  description = "Node name for worker1"
  type        = string
}

variable "worker1_ip" {
  description = "IP address of worker1"
  type        = string
}

variable "worker1_gateway" {
  description = "Gateway for worker1"
  type        = string
}

variable "worker1_username" {
  description = "Username for worker1"
  type        = string
}

variable "worker1_password" {
  description = "Password for worker1"
  type        = string
  sensitive   = true
}

variable "worker1_dns" {
  description = "DNS servers for worker1"
  type        = list(string)
}

variable "worker1_datastore_id" {
  description = "Datastore ID for worker1"
  type        = string
}

variable "worker1_cpu_core" {
  description = "CPU cores for worker1"
  type        = number
}

variable "worker1_memory" {
  description = "Memory (MB) for worker1"
  type        = number
}

variable "worker1_storage" {
  description = "storage for worker1"
  type        = number
}



# --------------------
# worker2 Variables
# --------------------
variable "worker2_name" {
  description = "Name of worker2"
  type        = string
}

variable "worker2_node_name" {
  description = "Node name for worker2"
  type        = string
}

variable "worker2_ip" {
  description = "IP address of worker2"
  type        = string
}

variable "worker2_gateway" {
  description = "Gateway for worker2"
  type        = string
}

variable "worker2_username" {
  description = "Username for worker2"
  type        = string
}

variable "worker2_password" {
  description = "Password for worker2"
  type        = string
  sensitive   = true
}

variable "worker2_dns" {
  description = "DNS servers for worker2"
  type        = list(string)
}

variable "worker2_datastore_id" {
  description = "Datastore ID for worker2"
  type        = string
}

variable "worker2_cpu_core" {
  description = "CPU cores for worker2"
  type        = number
}

variable "worker2_memory" {
  description = "Memory (MB) for worker2"
  type        = number
}

variable "worker2_storage" {
  description = "storage for worker2"
  type        = number
}



# --------------------
# prometheus Variables
# --------------------
variable "prometheus_name" {
  description = "Name of prometheus"
  type        = string
}

variable "prometheus_node_name" {
  description = "Node name for prometheus"
  type        = string
}

variable "prometheus_ip" {
  description = "IP address of prometheus"
  type        = string
}

variable "prometheus_gateway" {
  description = "Gateway for prometheus"
  type        = string
}

variable "prometheus_username" {
  description = "Username for prometheus"
  type        = string
}

variable "prometheus_password" {
  description = "Password for prometheus"
  type        = string
  sensitive   = true
}

variable "prometheus_dns" {
  description = "DNS servers for prometheus"
  type        = list(string)
}

variable "prometheus_datastore_id" {
  description = "Datastore ID for prometheus"
  type        = string
}

variable "prometheus_cpu_core" {
  description = "CPU cores for prometheus"
  type        = number
}

variable "prometheus_memory" {
  description = "Memory (MB) for prometheus"
  type        = number
}

variable "prometheus_storage" {
  description = "storage for prometheus"
  type        = number
}




# --------------------
# NTP Variables
# --------------------
variable "ntp_name" {
  description = "Name of ntp"
  type        = string
}

variable "ntp_node_name" {
  description = "Node name for ntp"
  type        = string
}

variable "ntp_ip" {
  description = "IP address of ntp"
  type        = string
}

variable "ntp_gateway" {
  description = "Gateway for ntp"
  type        = string
}

variable "ntp_username" {
  description = "Username for ntp"
  type        = string
}

variable "ntp_password" {
  description = "Password for ntp"
  type        = string
  sensitive   = true
}

variable "ntp_dns" {
  description = "DNS servers for ntp"
  type        = list(string)
}

variable "ntp_datastore_id" {
  description = "Datastore ID for ntp"
  type        = string
}

variable "ntp_cpu_core" {
  description = "CPU cores for ntp"
  type        = number
}

variable "ntp_memory" {
  description = "Memory (MB) for ntp"
  type        = number
}

variable "ntp_storage" {
  description = "storage for ntp"
  type        = number
}



