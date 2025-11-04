# master1
module "master1" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.master1_name
  node_name           = var.master1_node_name
  ip_address          = var.master1_ip
  gateway             = var.master1_gateway
  username            = var.master1_username
  password            = var.master1_password
  dns_servers         = var.master1_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.master1_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.master1_cpu_core
  memory              = var.master1_memory
  disk_size           = var.master1_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image,
    proxmox_virtual_environment_file.cloud_config
  ]
}

# master2
module "master2" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.master2_name
  node_name           = var.master2_node_name
  ip_address          = var.master2_ip
  gateway             = var.master2_gateway
  username            = var.master2_username
  password            = var.master2_password
  dns_servers         = var.master2_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.master2_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.master2_cpu_core
  memory              = var.master2_memory
  disk_size           = var.master2_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image,
    proxmox_virtual_environment_file.cloud_config
  ]
}


# worker1
module "worker1" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.worker1_name
  node_name           = var.worker1_node_name
  ip_address          = var.worker1_ip
  gateway             = var.worker1_gateway
  username            = var.worker1_username
  password            = var.worker1_password
  dns_servers         = var.worker1_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.worker1_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.worker1_cpu_core
  memory              = var.worker1_memory
  disk_size           = var.worker1_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image,
    proxmox_virtual_environment_file.cloud_config
  ]
}

# worker2
module "worker2" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.worker2_name
  node_name           = var.worker2_node_name
  ip_address          = var.worker2_ip
  gateway             = var.worker2_gateway
  username            = var.worker2_username
  password            = var.worker2_password
  dns_servers         = var.worker2_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.worker2_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.worker2_cpu_core
  memory              = var.worker2_memory
  disk_size           = var.worker2_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image,
    proxmox_virtual_environment_file.cloud_config
  ]
}

module "prometheus" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.prometheus_name
  node_name           = var.prometheus_node_name
  ip_address          = var.prometheus_ip
  gateway             = var.prometheus_gateway
  username            = var.prometheus_username
  password            = var.prometheus_password
  dns_servers         = var.prometheus_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.master1_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.prometheus_cpu_core
  memory              = var.prometheus_memory
  disk_size           = var.prometheus_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image,
    proxmox_virtual_environment_file.cloud_config
  ]
}


module "ntp" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.ntp_name
  node_name           = var.ntp_node_name
  ip_address          = var.ntp_ip
  gateway             = var.ntp_gateway
  username            = var.ntp_username
  password            = var.ntp_password
  dns_servers         = var.ntp_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.master1_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.ntp_cpu_core
  memory              = var.ntp_memory
  disk_size           = var.ntp_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image,
    proxmox_virtual_environment_file.cloud_config
  ]
}




resource "proxmox_virtual_environment_download_file" "ubuntu_cloud_image" {
  content_type = "import"
  datastore_id = "local"
  node_name    = "cepl-proxmox-server2"
  url          = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
  # need to rename the file to *.qcow2 to indicate the actual file format for import
  file_name = "noble-server-cloudimg-amd64.qcow2"
}

resource "proxmox_virtual_environment_file" "cloud_config" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = "cepl-proxmox-server2"

  source_raw {
    data = <<-EOF
    #cloud-config
    packages:
      - qemu-guest-agent
      - openssh-server
      - nfs-common

    runcmd:
      - systemctl enable qemu-guest-agent
      - systemctl start qemu-guest-agent
      - systemctl enable ssh
      - systemctl start ssh
      - sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/' /etc/ssh/sshd_config.d/*
      - systemctl restart ssh

    EOF

    file_name = "cloud-config.yaml"
  }
}
