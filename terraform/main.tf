# VM1
module "vm1" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.vm1_name
  node_name           = var.vm1_node_name
  ip_address          = var.vm1_ip
  gateway             = var.vm1_gateway
  username            = var.vm1_username
  password            = var.vm1_password
  dns_servers         = var.vm1_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.vm1_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.vm1_cpu_core
  memory              = var.vm1_memory

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image,
    proxmox_virtual_environment_file.cloud_config
  ]
}

# VM2
module "vm2" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.vm2_name
  node_name           = var.vm2_node_name
  ip_address          = var.vm2_ip
  gateway             = var.vm2_gateway
  username            = var.vm2_username
  password            = var.vm2_password
  dns_servers         = var.vm2_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  datastore_id        = var.vm2_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
  cpu_cores           = var.vm2_cpu_core
  memory              = var.vm2_memory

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
