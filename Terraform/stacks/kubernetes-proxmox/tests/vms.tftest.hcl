mock_provider "proxmox" {}

variables {
  proxmox_api_url = "https://pve-03.local.sinlessindustries.com:8006/api2/json"
  cluster_name    = "rke2-example"
  bootstrap_user  = "sinless777"
  ssh_public_keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBkjTn52EgePt+8DVMSKj+6y/cm2nypA4/WqoyUmCJrL example"]
  dns_servers     = ["192.0.2.53"]
  nodes = {
    example-cp-01 = {
      vm_id     = 9100, template_id = 9013, target_node = "pve-03", role = "control_plane",
      cores     = 4, memory_mib = 8192, disk_gib = 40, storage = "Disk_4", bridge = "vmbr0",
      ipv4_cidr = "192.0.2.20/24", gateway = "192.0.2.1"
    }
  }
}

run "debian_template_plan" {
  command = plan
  assert {
    condition     = output.nodes["example-cp-01"].vm_id == 9100 && output.nodes["example-cp-01"].target_node == "pve-03" && output.nodes["example-cp-01"].disk_gib == 40
    error_message = "The guest plan did not preserve the selected VM ID and local template placement."
  }
  assert {
    condition     = output.nodes["example-cp-01"].boot_ssd == true
    error_message = "Control-plane boot disks must advertise SSD emulation."
  }
}

run "refuse_incorrect_template_placement" {
  command = plan
  variables {
    nodes = {
      example-cp-01 = {
        vm_id     = 9100, template_id = 9011, target_node = "pve-03", role = "control_plane",
        cores     = 4, memory_mib = 8192, disk_gib = 40, storage = "Disk_4", bridge = "vmbr0",
        ipv4_cidr = "192.0.2.20/24", gateway = "192.0.2.1"
      }
    }
  }
  expect_failures = [var.nodes]
}

run "default_boot_disk" {
  command = plan
  variables {
    nodes = {
      example-cp-01 = {
        vm_id     = 9100, template_id = 9013, target_node = "pve-03", role = "control_plane",
        cores     = 4, memory_mib = 8192, storage = "Disk_4", bridge = "vmbr0",
        ipv4_cidr = "192.0.2.20/24", gateway = "192.0.2.1"
      }
    }
  }
  assert {
    condition     = output.nodes["example-cp-01"].disk_gib == 64
    error_message = "New Kubernetes VMs should default to a 64 GiB boot disk."
  }
}

run "worker_boot_disk_has_ssd_and_100_gib" {
  command = plan
  variables {
    nodes = {
      example-cp-01 = {
        vm_id     = 9100, template_id = 9013, target_node = "pve-03", role = "control_plane",
        cores     = 4, memory_mib = 8192, storage = "Disk_4", bridge = "vmbr0",
        ipv4_cidr = "192.0.2.20/24", gateway = "192.0.2.1"
      }
      example-wk-01 = {
        vm_id     = 9110, template_id = 9013, target_node = "pve-03", role = "worker",
        cores     = 4, memory_mib = 8192, storage = "Disk_4", bridge = "vmbr0",
        ipv4_cidr = "192.0.2.21/24", gateway = "192.0.2.1"
      }
    }
  }
  assert {
    condition     = output.nodes["example-wk-01"].boot_ssd == true && output.nodes["example-wk-01"].disk_gib == 100
    error_message = "Worker boot disks must default to 100 GiB with SSD emulation enabled."
  }
}
