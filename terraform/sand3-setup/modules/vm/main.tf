resource "proxmox_virtual_environment_vm" "this" {
  name      = var.name
  node_name = var.node_name

  agent {
    # read 'Qemu guest agent' section, change to true only when ready
    enabled = true
  }



  #should be true if qemu agent is not installed / enabled on the VM
  #stop_on_destroy = true

  initialization {
    ip_config {
      ipv4 {
        address = "${var.ip_address}/24"
        gateway = var.gateway
      }
    }

    user_account {
      username = var.username
      password = var.password
    }

    dns {
      servers = var.dns_servers
    }

    vendor_data_file_id = var.vendor_data_file_id
  }

  disk {
    datastore_id = var.datastore_id
    import_from  = var.import_from
    interface    = "virtio0"
    iothread     = true
    discard      = "on"
    size         = var.disk_size
  }

  network_device {
    bridge = "vmbr0"
  }

  cpu {
    cores        = var.cpu_cores
    type         = "x86-64-v2-AES"  # recommended for modern CPUs
  }

  memory {
    dedicated = var.memory
    floating  = var.memory # set equal to dedicated to enable ballooning
  }

}

