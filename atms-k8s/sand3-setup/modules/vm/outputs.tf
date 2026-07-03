output "vm_id" {
  value = proxmox_virtual_environment_vm.this.id
}

output "vm_name" {
  value = proxmox_virtual_environment_vm.this.name
}

output "vm_ip" {
  value = var.ip_address
}

output "vm_gateway" {
  value = var.gateway
}

output "vm_username" {
  value = var.username
}

output "vm_password" {
  value = var.password
  sensitive = true   # hides password in terraform plan/apply output
}

output "vm_storage" {
  value = var.disk_size
}

output "vm_cpu_core" {
  value = var.cpu_cores  
}

output "vm_memory" {
 value = var.memory
}
