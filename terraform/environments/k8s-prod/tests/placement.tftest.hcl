mock_provider "proxmox" {}
mock_provider "talos" {}

variables {
  network_verified = true
  api_vip          = "10.42.0.246"
  iso_file_ids     = { pve-01 = "local:iso/talos.iso", pve-02 = "local:iso/talos.iso", pve-03 = "local:iso/talos.iso" }
  nodes = {
    talos-prod-cp-01     = { host = "pve-03", role = "controlplane", id = 240, address = "10.42.0.240", mac = "02:42:00:00:00:f0", storage = "local-lvm", cores = 2, memory = 4096, disk = 20 }
    talos-prod-cp-02     = { host = "pve-02", role = "controlplane", id = 241, address = "10.42.0.241", mac = "02:42:00:00:00:f1", storage = "pve02-disk01", cores = 2, memory = 4096, disk = 20 }
    talos-prod-cp-03     = { host = "pve-01", role = "controlplane", id = 242, address = "10.42.0.242", mac = "02:42:00:00:00:f2", storage = "local-lvm", cores = 2, memory = 4096, disk = 20 }
    talos-prod-worker-01 = { host = "pve-02", role = "worker", id = 243, address = "10.42.0.243", mac = "02:42:00:00:00:f3", storage = "pve02-disk02", cores = 4, memory = 8192, disk = 40 }
    talos-prod-worker-02 = { host = "pve-03", role = "worker", id = 244, address = "10.42.0.244", mac = "02:42:00:00:00:f4", storage = "Disk_4", cores = 4, memory = 8192, disk = 40 }
    talos-prod-worker-03 = { host = "pve-02", role = "worker", id = 245, address = "10.42.0.245", mac = "02:42:00:00:00:f5", storage = "pve02-disk03", cores = 4, memory = 8192, disk = 40 }
  }
}

run "production_plan" {
  command = plan
  assert {
    condition = alltrue([for host in ["pve-01", "pve-02", "pve-03"] :
      length([for vm in proxmox_virtual_environment_vm.node : vm if vm.node_name == host && contains(vm.tags, "controlplane")]) == 1
    ])
    error_message = "Expected one control-plane VM on each Proxmox host."
  }
  assert {
    condition = length(proxmox_virtual_environment_vm.node) == 6 && length([
      for vm in proxmox_virtual_environment_vm.node : vm if contains(vm.tags, "worker") && contains(["pve-02", "pve-03"], vm.node_name)
    ]) == 3
    error_message = "Expected three workers exclusively on pve-02 and pve-03."
  }
}

run "unverified_network" {
  command = plan
  variables { network_verified = false }
  expect_failures = [terraform_data.preflight]
}

run "vip_collision" {
  command = plan
  variables { api_vip = "10.42.0.240" }
  expect_failures = [terraform_data.preflight]
}

run "longhorn_pilot_two_hosts" {
  command = plan
  assert {
    condition = alltrue([for name, vm in proxmox_virtual_environment_vm.node :
      contains(["talos-prod-worker-01", "talos-prod-worker-02"], name)
      ? length([for d in vm.disk : d if d.interface == "scsi1" && d.size == 20 && d.datastore_id == (name == "talos-prod-worker-01" ? "pve02-disk02" : "Disk_4")]) == 1
      : length(vm.disk) == 1
    ])
    error_message = "Each pilot worker gets a separate 20 GiB data disk; other VMs keep only their boot disks."
  }
}

run "longhorn_pilot_same_host_refused" {
  command = plan
  variables {
    longhorn_pilot_disks = {
      talos-prod-worker-01 = { datastore = "pve02-disk04", size_gib = 20 }
      talos-prod-worker-03 = { datastore = "pve02-disk05", size_gib = 20 }
    }
  }
  expect_failures = [var.longhorn_pilot_disks]
}
