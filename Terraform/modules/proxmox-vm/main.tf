locals {
  ipv4      = var.cloud_init.ipv4
  ipv6      = var.cloud_init.ipv6
  managed   = toset(keys(var.disks))
  preserved = setsubtract(setunion(var.preserve_disk_slots, toset([var.boot_disk_slot])), local.managed)

  ipconfig0 = join(",", compact([
    local.ipv4.mode == "none" ? null : "ip=${local.ipv4.mode == "static" ? local.ipv4.address : local.ipv4.mode}",
    local.ipv4.gateway == null ? null : "gw=${local.ipv4.gateway}",
    local.ipv6.mode == "none" ? null : "ip6=${local.ipv6.mode == "static" ? local.ipv6.address : local.ipv6.mode}",
    local.ipv6.gateway == null ? null : "gw6=${local.ipv6.gateway}",
  ]))
}

resource "proxmox_vm_qemu" "this" {
  name        = var.name
  vmid        = var.vm_id
  target_node = var.target_node
  description = var.description
  pool        = var.pool

  clone_id     = var.template_id
  full_clone   = true
  force_create = true

  cpu {
    cores   = var.cpu.cores
    sockets = var.cpu.sockets
    type    = var.cpu.type
  }

  memory                 = var.memory_mib
  balloon                = 0
  power_state            = var.power_state
  start_at_node_boot     = var.start_at_node_boot
  protection             = var.protection
  agent                  = var.qemu_guest_agent ? 1 : 0
  define_connection_info = false

  os_type      = "cloud-init"
  ciuser       = var.cloud_init.username
  sshkeys      = join("\n", distinct([for key in var.cloud_init.ssh_public_keys : trimspace(key)]))
  ipconfig0    = local.ipconfig0
  nameserver   = length(var.cloud_init.dns_servers) == 0 ? null : join(" ", var.cloud_init.dns_servers)
  searchdomain = var.cloud_init.search_domain
  ciupgrade    = var.cloud_init.upgrade_packages
  cicustom = length(var.cloud_init.snippets) == 0 ? null : join(",", [
    for kind, ref in var.cloud_init.snippets : "${kind}=${ref}"
  ])

  network {
    id       = 0
    model    = "virtio"
    bridge   = var.network.bridge
    tag      = var.network.vlan_id
    firewall = var.network.firewall
  }

  disk {
    slot    = var.cloud_init.drive_slot
    type    = "cloudinit"
    storage = var.cloud_init.storage
  }

  dynamic "disk" {
    for_each = local.preserved
    content {
      slot = disk.value
      type = "ignore"
    }
  }

  dynamic "disk" {
    for_each = var.disks
    content {
      slot       = disk.key
      type       = "disk"
      storage    = disk.value.storage
      size       = "${disk.value.size_gib}G"
      format     = disk.value.format
      backup     = disk.value.backup
      discard    = disk.value.discard
      iothread   = disk.value.iothread
      emulatessd = disk.value.ssd
    }
  }

  lifecycle {
    precondition {
      condition     = var.vm_id != var.template_id
      error_message = "The destination VM ID cannot be the template ID."
    }

    precondition {
      condition = (
        !contains(local.managed, var.cloud_init.drive_slot) &&
        !contains(local.preserved, var.cloud_init.drive_slot) &&
        !contains(var.preserve_disk_slots, var.boot_disk_slot) &&
        length(setintersection(var.preserve_disk_slots, local.managed)) == 0
      )
      error_message = "Cloud-Init, boot, managed, and explicitly preserved disk slots cannot conflict."
    }
  }
}
