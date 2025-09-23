## Install Proxmox OS on Server Machine

- https://www.proxmox.com/en/products/proxmox-virtual-environment/get-started

## Add additional storages from mount points avialbe on server

# Using GUI

- Server View > Select server > Disks > LVM-Thin > Create Thinpool > select disk > Name disk > click create button

### Setup Ubuntu Server (WorkDir terraform/k8s-server-setup)

- terraform apply

### Setup microK8s (WorkDir /mnt/cepl/ansible-playbook)
- ansible-playbook playbooks/install_microk8s.yml

### Install tis services using helm
