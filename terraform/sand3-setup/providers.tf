terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.83.0"
    }
  }
}

provider "proxmox" {
  endpoint  = "https://192.168.75.122:8006"
  api_token = "root@pam!sand-office=0083838a-cd0f-4a04-bfd4-ff70b03e6435" 
  insecure  = true
  ssh {
    agent    = true
    username = "root"
    password = "Itspe@1234"
  }
}
