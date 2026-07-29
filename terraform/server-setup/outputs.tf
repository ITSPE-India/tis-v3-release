output "master1_details" {
  value = {
    id       = module.master1.vm_id
    name     = module.master1.vm_name
    ip       = module.master1.vm_ip
    gateway  = module.master1.vm_gateway
    username = module.master1.vm_username
    password = module.master1.vm_password
    disk_size = module.master1.vm_storage
    cpu_cores = module.master1.vm_cpu_core
    memory    = module.master1.vm_memory
  }
  sensitive = true   # hides sensitive data when showing outputs
}


output "master2_details" {
  value = {
    id       = module.master2.vm_id
    name     = module.master2.vm_name
    ip       = module.master2.vm_ip
    gateway  = module.master2.vm_gateway
    username = module.master2.vm_username
    password = module.master2.vm_password
    disk_size = module.master2.vm_storage
    cpu_cores = module.master2.vm_cpu_core
    memory    = module.master2.vm_memory
  }
  sensitive = true
}


output "master3_details" {
  value = {
    id       = module.master3.vm_id
    name     = module.master3.vm_name
    ip       = module.master3.vm_ip
    gateway  = module.master3.vm_gateway
    username = module.master3.vm_username
    password = module.master3.vm_password
    disk_size = module.master3.vm_storage
    cpu_cores = module.master3.vm_cpu_core
    memory    = module.master3.vm_memory
  }
  sensitive = true   # hides sensitive data when showing outputs
}


output "worker1_details" {
  value = {
    id       = module.worker1.vm_id
    name     = module.worker1.vm_name
    ip       = module.worker1.vm_ip
    gateway  = module.worker1.vm_gateway
    username = module.worker1.vm_username
    password = module.worker1.vm_password
    disk_size = module.worker1.vm_storage
    cpu_cores = module.worker1.vm_cpu_core
    memory    = module.worker1.vm_memory
  }
  sensitive = true
}

output "worker2_details" {
  value = {
    id       = module.worker2.vm_id
    name     = module.worker2.vm_name
    ip       = module.worker2.vm_ip
    gateway  = module.worker2.vm_gateway
    username = module.worker2.vm_username
    password = module.worker2.vm_password
    disk_size = module.worker2.vm_storage
    cpu_cores = module.worker2.vm_cpu_core
    memory    = module.worker2.vm_memory
  }
  sensitive = true
}



output "worker3_details" {
  value = {
    id       = module.worker3.vm_id
    name     = module.worker3.vm_name
    ip       = module.worker3.vm_ip
    gateway  = module.worker3.vm_gateway
    username = module.worker3.vm_username
    password = module.worker3.vm_password
    disk_size = module.worker3.vm_storage
    cpu_cores = module.worker3.vm_cpu_core
    memory    = module.worker3.vm_memory
  }
  sensitive = true
}


output "worker4_details" {
  value = {
    id       = module.worker4.vm_id
    name     = module.worker4.vm_name
    ip       = module.worker4.vm_ip
    gateway  = module.worker4.vm_gateway
    username = module.worker4.vm_username
    password = module.worker4.vm_password
    disk_size = module.worker4.vm_storage
    cpu_cores = module.worker4.vm_cpu_core
    memory    = module.worker4.vm_memory
  }
  sensitive = true
}

output "sumo_server_details" {
  value = {
    id       = module.sumo_server.vm_id
    name     = module.sumo_server.vm_name
    ip       = module.sumo_server.vm_ip
    gateway  = module.sumo_server.vm_gateway
    username = module.sumo_server.vm_username
    password = module.sumo_server.vm_password
    disk_size = module.sumo_server.vm_storage
    cpu_cores = module.sumo_server.vm_cpu_core
    memory    = module.sumo_server.vm_memory
  }
  sensitive = true
}

output "test_server2_details" {
  value = {
    id       = module.test_server2.vm_id
    name     = module.test_server2.vm_name
    ip       = module.test_server2.vm_ip
    gateway  = module.test_server2.vm_gateway
    username = module.test_server2.vm_username
    password = module.test_server2.vm_password
    disk_size = module.test_server2.vm_storage
    cpu_cores = module.test_server2.vm_cpu_core
    memory    = module.test_server2.vm_memory
  }
  sensitive = true
}


output "osrm_details" {
  value = {
    id       = module.osrm.vm_id
    name     = module.osrm.vm_name
    ip       = module.osrm.vm_ip
    gateway  = module.osrm.vm_gateway
    username = module.osrm.vm_username
    password = module.osrm.vm_password
    disk_size = module.osrm.vm_storage
    cpu_cores = module.osrm.vm_cpu_core
    memory    = module.osrm.vm_memory
  }
  sensitive = true
}
