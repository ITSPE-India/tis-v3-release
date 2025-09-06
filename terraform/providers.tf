terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.83.0"
    }
  }
}

provider "proxmox" {
  endpoint  = "https://192.168.1.5:8006"
  api_token = "root@pam!itspe=0e9ee126-21e5-478d-979d-4b21490fb026"
  insecure  = true
  ssh {
    agent    = true
    username = "root"
    password = "itspe@123"
  }
}
