provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = false
}

resource "terraform_data" "adoption_guard" {
  lifecycle {
    precondition {
      condition     = var.adopt_existing_vms
      error_message = "This environment is for adopting the existing collectors only. Enable adopt_existing_vms to review the existing replica import."
    }
  }
}

# Keep this module address and VM name stable: VM 257 is already in state.
module "primary_candidate" {
  source   = "../../modules/proxmox-vm"
  for_each = var.primary_candidate == null ? {} : { primary = var.primary_candidate }

  vm = {
    name        = "prometheus-primary-candidate"
    node_name   = "pve-01"
    vm_id       = each.value.vm_id
    description = "Staged replacement for Prometheus LXC 105"
    cpu_type    = "host"
    os_type     = "l26"
    cores       = 2
    memory_mib  = 2048
    started     = true
    on_boot     = true
    disks = [{
      datastore_id = each.value.datastore_id
      size_gib     = each.value.disk_gib
      import_from  = each.value.image_file_id
    }]
    networks = [{ bridge = "vmbr0", mac_address = each.value.mac_address }]
    cloud_init = {
      datastore_id      = each.value.datastore_id
      user_data_file_id = each.value.user_data_file_id
      ssh_keys          = each.value.ssh_keys
      ipv4              = [{ address = each.value.ipv4_address, gateway = each.value.ipv4_gateway }]
      dns_servers       = each.value.dns_servers
    }
  }

  depends_on = [terraform_data.adoption_guard]
}

module "replica" {
  source = "../../modules/proxmox-vm"

  vm = {
    name          = "prometheus-02"
    node_name     = "pve-04"
    vm_id         = 254
    description   = ""
    os_type       = "l26"
    cores         = 2
    cpu_type      = "host"
    memory_mib    = 2048
    scsi_hardware = "virtio-scsi-single"
    boot_order    = ["scsi0"]
    started       = true
    on_boot       = true
    agent_enabled = true
    protection    = false
    disks = [{
      datastore_id = "local-lvm"
      size_gib     = 16
      discard      = "on"
      iothread     = true
      ssd          = true
    }]
    iso      = { file_id = "local:iso/prometheus-254-seed.iso" }
    networks = [{ bridge = "vmbr0", mac_address = "02:42:00:00:01:fe" }]
  }

  depends_on = [terraform_data.adoption_guard]
}

import {
  for_each = var.adopt_existing_vms ? toset(["pve-04/254"]) : toset([])
  to       = module.replica.proxmox_virtual_environment_vm.this
  id       = each.key
}

output "collectors" {
  value = {
    primary_candidate = try({ kind = "qemu", node_name = module.primary_candidate["primary"].node_name, vm_id = module.primary_candidate["primary"].vm_id }, null)
    replica           = { kind = "qemu", node_name = module.replica.node_name, vm_id = module.replica.vm_id }
  }
}
