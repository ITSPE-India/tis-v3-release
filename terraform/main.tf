terraform {
  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      version = "0.83.0"
    }
  }
}

provider "proxmox" {
  endpoint = "https://192.168.1.5:8006"
  api_token = "root@pam!itspe=0e9ee126-21e5-478d-979d-4b21490fb026"
  insecure = true
  ssh {
    agent    = true
    username = "root"
    password = "itspe@123"
  }
}

resource "proxmox_virtual_environment_vm" "test_vm" {
  name      = "test-ubuntu"
  node_name = "cepl-proxmox-server2"

  agent {
    # read 'Qemu guest agent' section, change to true only when ready
    enabled = true
  }



  #should be true if qemu agent is not installed / enabled on the VM
  #stop_on_destroy = true

  initialization {
    ip_config {
      ipv4 {
        address = "192.168.1.10/24"
        gateway = "192.168.1.1"
      }
    }

    user_account {
      username = "ubuntu"
      password = "itspe"
    }

    dns {
      servers = ["8.8.8.8", "1.1.1.1"]
    }

    vendor_data_file_id = proxmox_virtual_environment_file.cloud_config.id
  }

  disk {
    datastore_id = "sdc-storage"
    import_from  = proxmox_virtual_environment_download_file.ubuntu_cloud_image.id
    interface    = "virtio0"
    iothread     = true
    discard      = "on"
    size         = 20
  }

  network_device {
    bridge = "vmbr0"
  }

  cpu {
    cores        = 2
    type         = "x86-64-v2-AES"  # recommended for modern CPUs
  }

  memory {
    dedicated = 2048
    floating  = 2048 # set equal to dedicated to enable ballooning
  }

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
