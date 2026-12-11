provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = false
  # Set PROXMOX_VE_API_TOKEN through a dedicated SOPS-backed environment.
}

locals {
  # These are existing, running Vault/Consul voters, not new VM reservations.
  nodes = {
    ha-secrets-01 = { host = "pve-01", id = 251, mac = "BC:24:11:A1:AE:F3" }
    ha-secrets-02 = { host = "pve-03", id = 252, mac = "BC:24:11:DD:AC:78" }
    ha-secrets-03 = { host = "pve-04", id = 253, mac = "BC:24:11:56:8C:43" }
  }

  existing_vm_imports = var.adopt_existing_vms ? local.nodes : {}
}

# An empty state is not permission to create new guests.
resource "terraform_data" "adoption_guard" {
  lifecycle {
    precondition {
      condition     = var.adopt_existing_vms
      error_message = "This environment describes existing VMs only. Enable adopt_existing_vms to plan importing them; never apply a plan that creates, updates, replaces, or destroys a VM during adoption."
    }
  }
}

module "vm" {
  source   = "../../modules/proxmox-vm"
  for_each = local.nodes

  vm = {
    name          = each.key
    node_name     = each.value.host
    vm_id         = each.value.id
    description   = "Vault and Consul independent Raft voters; private management"
    os_type       = "l26"
    cores         = 2
    cpu_type      = "host"
    memory_mib    = 4096
    scsi_hardware = "virtio-scsi-single"
    boot_order    = ["scsi0"]
    started       = true
    on_boot       = true
    agent_enabled = true
    # The live VMs do not have Proxmox's protection flag enabled.
    # The shared module still has Terraform prevent_destroy.
    protection = false
    disks = [{
      datastore_id = "local-lvm"
      size_gib     = 24
      discard      = "on"
      iothread     = true
      ssd          = true
    }]
    iso      = { file_id = "local:iso/ha-secrets-${each.value.id}-seed.iso" }
    networks = [{ bridge = "vmbr0", mac_address = each.value.mac }]
  }

  depends_on = [terraform_data.adoption_guard]
}

import {
  for_each = local.existing_vm_imports
  to       = module.vm[each.key].proxmox_virtual_environment_vm.this
  id       = "${each.value.host}/${each.value.id}"
}

output "vms" {
  description = "Existing HA Vault/Consul VM identities by name."
  value = {
    for name, guest in module.vm : name => {
      vm_id     = guest.vm_id
      node_name = guest.node_name
    }
  }
}
