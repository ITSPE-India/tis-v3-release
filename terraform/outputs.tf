output "vm1_details" {
  value = {
    id       = module.vm1.vm_id
    name     = module.vm1.vm_name
    ip       = module.vm1.vm_ip
    gateway  = module.vm1.vm_gateway
    username = module.vm1.vm_username
    password = module.vm1.vm_password
  }
  sensitive = true   # hides sensitive data when showing outputs
}

output "vm2_details" {
  value = {
    id       = module.vm2.vm_id
    name     = module.vm2.vm_name
    ip       = module.vm2.vm_ip
    gateway  = module.vm2.vm_gateway
    username = module.vm2.vm_username
    password = module.vm2.vm_password
  }
  sensitive = true
}
