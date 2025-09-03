### Use below command to create VM template on Perticular Node

wget https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
mv noble-server-cloudimg-amd64.img ubuntu-cloud-init.qcow2
qemu-img resize ubuntu-cloud-init.qcow2 32G

vm_id=9000
template_name=ubuntu-24-template
storage_name=sdc-storage

qm create $vm_id --name $template_name --memory 2048 --cores 2 --net0 virtio,bridge=vmbr0
qm importdisk $vm_id ubuntu-cloud-init.qcow2 $storage_name

# Adjust the disk path if needed after import
qm set $vm_id --scsihw virtio-scsi-pci --scsi0 $storage_name:vm-$vm_id-disk-0

qm set $vm_id --ide2 $storage_name:cloudinit
qm set $vm_id --boot c --bootdisk scsi0
qm set $vm_id --serial0 socket --vga serial0

qm set $vm_id --ciuser ubuntu
qm set $vm_id --cipassword itspe
qm set $vm_id --ipconfig0 ip=dhcp
qm set $vm_id --onboot 1

qm config $vm_id
qm template $vm_id
