mock_provider "proxmox" {}

run "installer_iso" {
  command = plan

  variables {
    vm = {
      name          = "talos-lab"
      node_name     = "pve-03"
      vm_id         = 990
      machine       = "q35"
      efi_datastore = "local-lvm"
      boot_order    = ["scsi0", "ide2"]
      disks = [
        { datastore_id = "local-lvm", size_gib = 20 },
        { datastore_id = "local-lvm", size_gib = 40, interface = "scsi1" },
      ]
      iso      = { file_id = "local:iso/talos-amd64.iso" }
      networks = [{ bridge = "vmbr0", vlan_id = 100 }]
    }
  }

  assert {
    condition = (
      proxmox_virtual_environment_vm.this.bios == "ovmf" &&
      length(proxmox_virtual_environment_vm.this.disk) == 2 &&
      one(proxmox_virtual_environment_vm.this.cdrom).file_id == "local:iso/talos-amd64.iso" &&
      !proxmox_virtual_environment_vm.this.started &&
      !proxmox_virtual_environment_vm.this.on_boot &&
      proxmox_virtual_environment_vm.this.protection
    )
    error_message = "The ISO guest needs UEFI, two disks, and safe unattended defaults."
  }
}

run "cloud_image" {
  command = plan

  variables {
    vm = {
      name      = "debian-lab"
      node_name = "pve-04"
      vm_id     = 991
      disks     = [{ datastore_id = "local-lvm", size_gib = 16, import_from = "local:import/debian-amd64.qcow2" }]
      networks  = [{ bridge = "vmbr0" }]
      cloud_init = {
        datastore_id = "local-lvm"
        dns_servers  = ["192.0.2.53"]
        ipv4         = [{ address = "192.0.2.20/24", gateway = "192.0.2.1" }]
      }
    }
  }

  assert {
    condition = (
      proxmox_virtual_environment_vm.this.bios == "seabios" &&
      one(proxmox_virtual_environment_vm.this.disk).import_from == "local:import/debian-amd64.qcow2" &&
      one(one(one(proxmox_virtual_environment_vm.this.initialization).ip_config).ipv4).address == "192.0.2.20/24"
    )
    error_message = "The cloud guest must import its boot disk and pass the IPv4 address to cloud-init."
  }
}

run "reject_duplicate_disk_slots" {
  command = plan

  variables {
    vm = {
      name      = "bad-disks"
      node_name = "pve-03"
      vm_id     = 992
      disks = [
        { datastore_id = "local-lvm", size_gib = 16 },
        { datastore_id = "local-lvm", size_gib = 16 },
      ]
    }
  }

  expect_failures = [var.vm]
}

run "reject_unknown_boot_device" {
  command = plan

  variables {
    vm = {
      name       = "bad-boot"
      node_name  = "pve-03"
      vm_id      = 993
      disks      = [{ datastore_id = "local-lvm", size_gib = 16 }]
      boot_order = ["net0"]
    }
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}
