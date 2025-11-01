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

output "prometheus_details" {
  value = {
    id       = module.prometheus.vm_id
    name     = module.prometheus.vm_name
    ip       = module.prometheus.vm_ip
    gateway  = module.prometheus.vm_gateway
    username = module.prometheus.vm_username
    password = module.prometheus.vm_password
    disk_size = module.prometheus.vm_storage
    cpu_cores = module.prometheus.vm_cpu_core
    memory    = module.prometheus.vm_memory
  }
  sensitive = true
}

output "ntp_details" {
  value = {
    id       = module.ntp.vm_id
    name     = module.ntp.vm_name
    ip       = module.ntp.vm_ip
    gateway  = module.ntp.vm_gateway
    username = module.ntp.vm_username
    password = module.ntp.vm_password
    disk_size = module.ntp.vm_storage
    cpu_cores = module.ntp.vm_cpu_core
    memory    = module.ntp.vm_memory
  }
  sensitive = true
}
