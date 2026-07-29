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
# master3 Variables
# --------------------
variable "master3_name" {
  description = "Name of master3"
  type        = string
}

variable "master3_node_name" {
  description = "Node name for master3"
  type        = string
}

variable "master3_ip" {
  description = "IP address of master3"
  type        = string
}

variable "master3_gateway" {
  description = "Gateway for master3"
  type        = string
}

variable "master3_username" {
  description = "Username for master3"
  type        = string
}

variable "master3_password" {
  description = "Password for master3"
  type        = string
  sensitive   = true
}

variable "master3_dns" {
  description = "DNS servers for master3"
  type        = list(string)
}

variable "master3_datastore_id" {
  description = "Datastore ID for master3"
  type        = string
}

variable "master3_cpu_core" {
  description = "CPU cores for master3"
  type        = number
}

variable "master3_memory" {
  description = "Memory (MB) for master3"
  type        = number
}

variable "master3_storage" {
  description = "storage for master3"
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
# worker3 Variables
# --------------------
variable "worker3_name" {
  description = "Name of worker3"
  type        = string
}

variable "worker3_node_name" {
  description = "Node name for worker3"
  type        = string
}

variable "worker3_ip" {
  description = "IP address of worker3"
  type        = string
}

variable "worker3_gateway" {
  description = "Gateway for worker3"
  type        = string
}

variable "worker3_username" {
  description = "Username for worker3"
  type        = string
}

variable "worker3_password" {
  description = "Password for worker3"
  type        = string
  sensitive   = true
}

variable "worker3_dns" {
  description = "DNS servers for worker3"
  type        = list(string)
}

variable "worker3_datastore_id" {
  description = "Datastore ID for worker3"
  type        = string
}

variable "worker3_cpu_core" {
  description = "CPU cores for worker3"
  type        = number
}

variable "worker3_memory" {
  description = "Memory (MB) for worker3"
  type        = number
}

variable "worker3_storage" {
  description = "storage for worker3"
  type        = number
}



# --------------------
# worker4 Variables
# --------------------
variable "worker4_name" {
  description = "Name of worker4"
  type        = string
}

variable "worker4_node_name" {
  description = "Node name for worker4"
  type        = string
}

variable "worker4_ip" {
  description = "IP address of worker4"
  type        = string
}

variable "worker4_gateway" {
  description = "Gateway for worker4"
  type        = string
}

variable "worker4_username" {
  description = "Username for worker4"
  type        = string
}

variable "worker4_password" {
  description = "Password for worker4"
  type        = string
  sensitive   = true
}

variable "worker4_dns" {
  description = "DNS servers for worker4"
  type        = list(string)
}

variable "worker4_datastore_id" {
  description = "Datastore ID for worker4"
  type        = string
}

variable "worker4_cpu_core" {
  description = "CPU cores for worker4"
  type        = number
}

variable "worker4_memory" {
  description = "Memory (MB) for worker4"
  type        = number
}

variable "worker4_storage" {
  description = "storage for worker4"
  type        = number
}


## --------------------
## sumo_server Variables
## --------------------
variable "sumo_server_name" {
  description = "Name of sumo_server"
  type        = string
}

variable "sumo_server_node_name" {
  description = "Node name for sumo_server"
  type        = string
}

variable "sumo_server_ip" {
  description = "IP address of sumo_server"
  type        = string
}

variable "sumo_server_gateway" {
  description = "Gateway for sumo_server"
  type        = string
}

variable "sumo_server_username" {
  description = "Username for sumo_server"
  type        = string
}

variable "sumo_server_password" {
  description = "Password for sumo_server"
  type        = string
  sensitive   = true
}

variable "sumo_server_dns" {
  description = "DNS servers for sumo_server"
  type        = list(string)
}

variable "sumo_server_datastore_id" {
  description = "Datastore ID for sumo_server"
  type        = string
}

variable "sumo_server_cpu_core" {
  description = "CPU cores for sumo_server"
  type        = number
}

variable "sumo_server_memory" {
  description = "Memory (MB) for sumo_server"
  type        = number
}

variable "sumo_server_storage" {
  description = "storage for sumo_server"
  type        = number
}



## --------------------
## test_server2 Variables
## --------------------
variable "test_server2_name" {
  description = "Name of test_server2"
  type        = string
}

variable "test_server2_node_name" {
  description = "Node name for test_server2"
  type        = string
}

variable "test_server2_ip" {
  description = "IP address of test_server2"
  type        = string
}

variable "test_server2_gateway" {
  description = "Gateway for test_server2"
  type        = string
}

variable "test_server2_username" {
  description = "Username for test_server2"
  type        = string
}

variable "test_server2_password" {
  description = "Password for test_server2"
  type        = string
  sensitive   = true
}

variable "test_server2_dns" {
  description = "DNS servers for test_server2"
  type        = list(string)
}

variable "test_server2_datastore_id" {
  description = "Datastore ID for test_server2"
  type        = string
}

variable "test_server2_cpu_core" {
  description = "CPU cores for test_server2"
  type        = number
}

variable "test_server2_memory" {
  description = "Memory (MB) for test_server2"
  type        = number
}

variable "test_server2_storage" {
  description = "storage for test_server2"
  type        = number
}










## --------------------
## osrm Variables
## --------------------
variable "osrm_name" {
  description = "Name of osrm"
  type        = string
}

variable "osrm_node_name" {
  description = "Node name for osrm"
  type        = string
}

variable "osrm_ip" {
  description = "IP address of osrm"
  type        = string
}

variable "osrm_gateway" {
  description = "Gateway for osrm"
  type        = string
}

variable "osrm_username" {
  description = "Username for osrm"
  type        = string
}

variable "osrm_password" {
  description = "Password for osrm"
  type        = string
  sensitive   = true
}

variable "osrm_dns" {
  description = "DNS servers for osrm"
  type        = list(string)
}

variable "osrm_datastore_id" {
  description = "Datastore ID for osrm"
  type        = string
}

variable "osrm_cpu_core" {
  description = "CPU cores for osrm"
  type        = number
}

variable "osrm_memory" {
  description = "Memory (MB) for osrm"
  type        = number
}

variable "osrm_storage" {
  description = "storage for osrm"
  type        = number
}
