terraform {
  required_version = ">= 1.10"
  required_providers {
    proxmox = { source = "Telmate/proxmox", version = "3.0.2-rc10" }
  }
}
variable "vm" {
  type = object({
    vmid         = number
    name         = string
    node         = string
    cores        = number
    memory_mib   = number
    boot_gib     = number
    boot_storage = string
    bridge       = string
    pve_api      = string
    iso          = string
    disks        = list(object({ slot = string, id = string, size_bytes = number }))
  })
  validation {
    condition = (
      var.vm.vmid == 9304 && var.vm.name == "truenas-pve04" && var.vm.node == "pve-04" &&
      var.vm.pve_api == "https://pve-04.local.sinlessindustries.com:8006/api2/json" &&
      var.vm.boot_storage == "local-lvm" && var.vm.bridge == "vmbr0" &&
      var.vm.boot_gib >= 32 && var.vm.memory_mib >= 8192 && var.vm.cores >= 2 &&
      length(var.vm.disks) == 4 &&
      toset([for d in var.vm.disks : d.slot]) == toset(["scsi1", "scsi2", "scsi3", "scsi4"]) &&
      toset([for d in var.vm.disks : d.id]) == toset([
        "wwn-0x6782bcb02738d200162f7e6816c5d714",
        "wwn-0x6782bcb02738d200162f7e6f173aca03",
        "wwn-0x6782bcb02738d200162f7e7617a5414f",
        "wwn-0x6782bcb02738d200162f7e7d1811b04c"
      ]) &&
      can(regex("^local:iso/TrueNAS-[0-9.]+[.]iso$", var.vm.iso))
    )
    error_message = "Only one protected TrueNAS VM on PVE04 and its four reviewed logical volumes are allowed."
  }
}

variable "proxmox_api_token_id" {
  type      = string
  sensitive = true
}
variable "proxmox_api_token_secret" {
  type      = string
  sensitive = true
}
provider "proxmox" {
  pm_api_url                  = var.vm.pve_api
  pm_api_token_id             = var.proxmox_api_token_id
  pm_api_token_secret         = var.proxmox_api_token_secret
  pm_tls_insecure             = false
  pm_minimum_permission_check = false
}

resource "proxmox_vm_qemu" "truenas" {
  name                   = var.vm.name
  target_node            = var.vm.node
  vmid                   = var.vm.vmid
  description            = "TrueNAS; 4 reviewed PERC volumes; managed by Terraform"
  power_state            = "stopped"
  start_at_node_boot     = false
  protection             = true
  force_create           = true
  define_connection_info = false
  bios                   = "seabios"
  boot                   = "order=ide2;scsi0"
  scsihw                 = "virtio-scsi-single"
  memory                 = var.vm.memory_mib
  balloon                = 0
  cpu {
    cores   = var.vm.cores
    sockets = 1
    type    = "host"
  }
  network {
    id     = 0
    model  = "virtio"
    bridge = var.vm.bridge
  }
  disk {
    type = "cdrom"
    slot = "ide2"
    iso  = var.vm.iso
  }
  disk {
    type    = "disk"
    slot    = "scsi0"
    storage = var.vm.boot_storage
    size    = "${var.vm.boot_gib}G"
    format  = "raw"
    backup  = true
  }
  # PVE requires root for real device paths. Ansible owns these exact slots.
  # Ignore them in Terraform so a later refresh never removes the attachments.
  dynamic "disk" {
    for_each = toset([for d in var.vm.disks : d.slot])
    content {
      type = "ignore"
      slot = disk.value
    }
  }
  lifecycle {
    prevent_destroy = true
  }
}
