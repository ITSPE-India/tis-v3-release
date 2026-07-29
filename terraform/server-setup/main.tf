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
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node1.id
  datastore_id        = var.master1_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1.id
  cpu_cores           = var.master1_cpu_core
  memory              = var.master1_memory
  disk_size           = var.master1_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1,
    proxmox_virtual_environment_file.cloud_config_node1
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
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node2.id
  datastore_id        = var.master2_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2.id
  cpu_cores           = var.master2_cpu_core
  memory              = var.master2_memory
  disk_size           = var.master2_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2,
    proxmox_virtual_environment_file.cloud_config_node2
  ]
}


# master3
module "master3" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.master3_name
  node_name           = var.master3_node_name
  ip_address          = var.master3_ip
  gateway             = var.master3_gateway
  username            = var.master3_username
  password            = var.master3_password
  dns_servers         = var.master3_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node1.id
  datastore_id        = var.master3_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1.id
  cpu_cores           = var.master3_cpu_core
  memory              = var.master3_memory
  disk_size           = var.master3_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1,
    proxmox_virtual_environment_file.cloud_config_node1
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
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node1.id
  datastore_id        = var.worker1_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1.id
  cpu_cores           = var.worker1_cpu_core
  memory              = var.worker1_memory
  disk_size           = var.worker1_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1,
    proxmox_virtual_environment_file.cloud_config_node1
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
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node1.id
  datastore_id        = var.worker2_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1.id
  cpu_cores           = var.worker2_cpu_core
  memory              = var.worker2_memory
  disk_size           = var.worker2_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1,
    proxmox_virtual_environment_file.cloud_config_node1
  ]
}


# worker3
module "worker3" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.worker3_name
  node_name           = var.worker3_node_name
  ip_address          = var.worker3_ip
  gateway             = var.worker3_gateway
  username            = var.worker3_username
  password            = var.worker3_password
  dns_servers         = var.worker3_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node2.id
  datastore_id        = var.worker3_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2.id
  cpu_cores           = var.worker3_cpu_core
  memory              = var.worker3_memory
  disk_size           = var.worker3_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2,
    proxmox_virtual_environment_file.cloud_config_node2
  ]
}


# worker4
module "worker4" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.worker4_name
  node_name           = var.worker4_node_name
  ip_address          = var.worker4_ip
  gateway             = var.worker4_gateway
  username            = var.worker4_username
  password            = var.worker4_password
  dns_servers         = var.worker4_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node2.id
  datastore_id        = var.worker4_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2.id
  cpu_cores           = var.worker4_cpu_core
  memory              = var.worker4_memory
  disk_size           = var.worker4_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2,
    proxmox_virtual_environment_file.cloud_config_node2
  ]
}

# sumo_server
module "sumo_server" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.sumo_server_name
  node_name           = var.sumo_server_node_name
  ip_address          = var.sumo_server_ip
  gateway             = var.sumo_server_gateway
  username            = var.sumo_server_username
  password            = var.sumo_server_password
  dns_servers         = var.sumo_server_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node2.id
  datastore_id        = var.sumo_server_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2.id
  cpu_cores           = var.sumo_server_cpu_core
  memory              = var.sumo_server_memory
  disk_size           = var.sumo_server_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2,
    proxmox_virtual_environment_file.cloud_config_node2
  ]
}

# test_server2
module "test_server2" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.test_server2_name
  node_name           = var.test_server2_node_name
  ip_address          = var.test_server2_ip
  gateway             = var.test_server2_gateway
  username            = var.test_server2_username
  password            = var.test_server2_password
  dns_servers         = var.test_server2_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node2.id
  datastore_id        = var.test_server2_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2.id
  cpu_cores           = var.test_server2_cpu_core
  memory              = var.test_server2_memory
  disk_size           = var.test_server2_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node1,
    proxmox_virtual_environment_file.cloud_config_node1
  ]
}



# osrm
module "osrm" {
  source = "./modules/vm"
  providers = {
    proxmox = proxmox
  }

  name                = var.osrm_name
  node_name           = var.osrm_node_name
  ip_address          = var.osrm_ip
  gateway             = var.osrm_gateway
  username            = var.osrm_username
  password            = var.osrm_password
  dns_servers         = var.osrm_dns
  vendor_data_file_id = proxmox_virtual_environment_file.cloud_config_node2.id
  datastore_id        = var.osrm_datastore_id
  import_from         = proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2.id
  cpu_cores           = var.osrm_cpu_core
  memory              = var.osrm_memory
  disk_size           = var.osrm_storage

  depends_on = [
    proxmox_virtual_environment_download_file.ubuntu_cloud_image_node2,
    proxmox_virtual_environment_file.cloud_config_node2
  ]
}




resource "proxmox_virtual_environment_download_file" "ubuntu_cloud_image_node1" {
  content_type = "import"
  datastore_id = "local"
  node_name    = "sand1"
  url          = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
  # need to rename the file to *.qcow2 to indicate the actual file format for import
  file_name = "noble-server-cloudimg-amd64.qcow2"
}


resource "proxmox_virtual_environment_download_file" "ubuntu_cloud_image_node2" {
  content_type = "import"
  datastore_id = "local"
  node_name    = "sand2"
  url          = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
  # need to rename the file to *.qcow2 to indicate the actual file format for import
  file_name = "noble-server-cloudimg-amd64.qcow2"
}


resource "proxmox_virtual_environment_file" "cloud_config_node1" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = "sand1"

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

resource "proxmox_virtual_environment_file" "cloud_config_node2" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = "sand2"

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
