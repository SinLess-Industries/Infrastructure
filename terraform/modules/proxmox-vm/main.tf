locals {
  boot_devices = concat(
    [for disk in var.vm.disks : disk.interface],
    var.vm.iso == null ? [] : [var.vm.iso.interface],
    [for i, nic in var.vm.networks : "net${i}"]
  )
}

resource "proxmox_virtual_environment_vm" "this" {
  name          = var.vm.name
  node_name     = var.vm.node_name
  vm_id         = var.vm.vm_id
  description   = var.vm.description
  tags          = sort(tolist(var.vm.tags))
  bios          = var.vm.efi_datastore == null ? "seabios" : "ovmf"
  machine       = var.vm.machine
  scsi_hardware = var.vm.scsi_hardware
  boot_order    = coalesce(var.vm.boot_order, [var.vm.disks[0].interface])
  started       = var.vm.started
  on_boot       = var.vm.on_boot
  protection    = var.vm.protection

  cpu {
    cores = var.vm.cores
    type  = var.vm.cpu_type
  }

  memory {
    dedicated = var.vm.memory_mib
    floating  = 0
  }

  agent {
    enabled = var.vm.agent_enabled
  }

  dynamic "operating_system" {
    for_each = var.vm.os_type[*]
    content {
      type = operating_system.value
    }
  }

  dynamic "efi_disk" {
    for_each = var.vm.efi_datastore[*]
    content {
      datastore_id      = efi_disk.value
      pre_enrolled_keys = false
      type              = "4m"
    }
  }

  dynamic "disk" {
    for_each = var.vm.disks
    content {
      interface    = disk.value.interface
      datastore_id = disk.value.datastore_id
      size         = disk.value.size_gib
      file_format  = disk.value.file_format
      import_from  = disk.value.import_from
      discard      = disk.value.discard
      iothread     = disk.value.iothread
      ssd          = disk.value.ssd
    }
  }

  dynamic "cdrom" {
    for_each = var.vm.iso[*]
    content {
      file_id   = cdrom.value.file_id
      interface = cdrom.value.interface
    }
  }

  network_device = [for nic in var.vm.networks : {
    bridge       = nic.bridge
    model        = "virtio"
    mac_address  = nic.mac_address
    vlan_id      = nic.vlan_id
    firewall     = nic.firewall
    disconnected = false
    enabled      = true
    mtu          = null
    queues       = null
    rate_limit   = null
    trunks       = null
  }]

  dynamic "initialization" {
    for_each = var.vm.cloud_init[*]
    content {
      datastore_id      = initialization.value.datastore_id
      user_data_file_id = initialization.value.user_data_file_id

      dynamic "user_account" {
        for_each = length(initialization.value.ssh_keys) == 0 ? [] : [initialization.value]
        content {
          username = user_account.value.username
          keys     = user_account.value.ssh_keys
        }
      }

      dynamic "dns" {
        for_each = length(initialization.value.dns_servers) > 0 ? [initialization.value.dns_servers] : []
        content {
          servers = dns.value
        }
      }

      dynamic "ip_config" {
        for_each = initialization.value.ipv4
        content {
          ipv4 {
            address = ip_config.value.address
            gateway = ip_config.value.gateway
          }
        }
      }
    }
  }

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = var.vm.boot_order == null ? true : length(var.vm.boot_order) > 0 && length(distinct(var.vm.boot_order)) == length(var.vm.boot_order) && alltrue([for device in var.vm.boot_order : contains(local.boot_devices, device)])
      error_message = "Boot order must list distinct disks, NICs, or the ISO drive defined for the VM."
    }

    precondition {
      condition     = var.vm.cloud_init == null || var.vm.iso == null ? true : var.vm.iso.interface != "ide2"
      error_message = "Cloud-init uses ide2 by default. Put the installer ISO on another CD-ROM interface or omit one of the drives."
    }
  }
}
