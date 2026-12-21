mock_provider "proxmox" {}

variables {
  name        = "vm-module-test"
  vm_id       = 4200
  template_id = 9000
  target_node = "pve-03"
  cpu         = { cores = 2 }
  memory_mib  = 4096
  network     = { bridge = "vmbr0" }
  cloud_init = {
    storage         = "local-lvm"
    username        = "ubuntu"
    ssh_public_keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBkjTn52EgePt+8DVMSKj+6y/cm2nypA4/WqoyUmCJrL terraform-test-only"]
  }
}

run "single_template_disk_and_cloudinit" {
  command = plan
  assert {
    condition     = length(proxmox_vm_qemu.this.disk) == 2 && one([for d in proxmox_vm_qemu.this.disk : d if d.type == "ignore"]).slot == "scsi0"
    error_message = "The template boot disk must be preserved and the Cloud-Init drive attached."
  }
  assert {
    condition     = one([for d in proxmox_vm_qemu.this.disk : d if d.type == "cloudinit"]).storage == "local-lvm" && proxmox_vm_qemu.this.ipconfig0 == "ip=dhcp"
    error_message = "The Cloud-Init disk and DHCP configuration are missing."
  }
  assert {
    condition     = proxmox_vm_qemu.this.force_create && proxmox_vm_qemu.this.protection && proxmox_vm_qemu.this.power_state == "stopped"
    error_message = "The plan must not adopt an existing guest, and creation defaults must be stopped and deletion-protected."
  }
}

run "multiple_disks_and_dual_stack" {
  command = plan
  variables {
    description = "Multiple disk test"
    memory_mib  = 12288
    cpu         = { cores = 4, sockets = 2 }
    network     = { bridge = "vmbr0", vlan_id = 42 }
    disks = {
      scsi0 = { storage = "local-lvm", size_gib = 64 }
      scsi1 = { storage = "local-lvm", size_gib = 128, discard = true }
      scsi2 = { storage = "local-lvm", size_gib = 256, backup = false }
    }
    cloud_init = {
      storage         = "ci-local"
      username        = "admin"
      ssh_public_keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBkjTn52EgePt+8DVMSKj+6y/cm2nypA4/WqoyUmCJrL terraform-test-only"]
      ipv4            = { mode = "static", address = "192.0.2.10/24", gateway = "192.0.2.1" }
      ipv6            = { mode = "static", address = "2001:db8::10/64", gateway = "2001:db8::1" }
      dns_servers     = ["192.0.2.53", "2001:db8::53"]
      search_domain   = "example.test"
      snippets        = { vendor = "local:snippets/vendor.yaml" }
    }
  }
  assert {
    condition     = length(proxmox_vm_qemu.this.disk) == 4 && one([for d in proxmox_vm_qemu.this.disk : d if d.slot == "scsi2"]).size == "256G"
    error_message = "The plan must contain three storage disks and a separate Cloud-Init drive."
  }
  assert {
    condition     = proxmox_vm_qemu.this.ipconfig0 == "ip=192.0.2.10/24,gw=192.0.2.1,ip6=2001:db8::10/64,gw6=2001:db8::1" && proxmox_vm_qemu.this.nameserver == "192.0.2.53 2001:db8::53"
    error_message = "Expected both IP families, gateways, and DNS addresses."
  }
  assert {
    condition     = proxmox_vm_qemu.this.memory == 12288 && proxmox_vm_qemu.this.cpu[0].cores == 4 && proxmox_vm_qemu.this.cpu[0].sockets == 2 && proxmox_vm_qemu.this.description == "Multiple disk test"
    error_message = "Expected the supplied CPU, RAM, and description."
  }
}

run "reject_cloudinit_data_disk_collision" {
  command = plan
  variables {
    disks = { ide2 = { storage = "local-lvm", size_gib = 32 } }
  }
  expect_failures = [proxmox_vm_qemu.this]
}

run "reject_destination_equal_to_template" {
  command = plan
  variables {
    vm_id = 9000
  }
  expect_failures = [proxmox_vm_qemu.this]
}

run "reject_invalid_cloudinit_static_address" {
  command = plan
  variables {
    cloud_init = {
      storage         = "local-lvm"
      username        = "ubuntu"
      ssh_public_keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBkjTn52EgePt+8DVMSKj+6y/cm2nypA4/WqoyUmCJrL terraform-test-only"]
      ipv4            = { mode = "static", address = "not-a-cidr" }
    }
  }
  expect_failures = [var.cloud_init]
}
