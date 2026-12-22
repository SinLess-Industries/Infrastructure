output "id" {
  description = "Provider resource identifier."
  value       = proxmox_vm_qemu.this.id
}

output "vm_id" {
  description = "Proxmox VM ID."
  value       = proxmox_vm_qemu.this.vmid
}

output "name" {
  description = "Proxmox guest name."
  value       = proxmox_vm_qemu.this.name
}

output "target_node" {
  description = "Proxmox node hosting the VM."
  value       = proxmox_vm_qemu.this.target_node
}

output "disk_ssd_emulation" {
  description = "Planned SSD emulation flags by persistent disk slot."
  value = {
    for disk in proxmox_vm_qemu.this.disk : disk.slot => disk.emulatessd
    if disk.type == "disk"
  }
}
