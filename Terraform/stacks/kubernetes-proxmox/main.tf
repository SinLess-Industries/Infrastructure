terraform {
  required_version = ">= 1.10"
  required_providers {
    proxmox = {
      source  = "Telmate/proxmox"
      version = "3.0.2-rc10"
    }
  }
}

provider "proxmox" {
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = false
  pm_debug            = false
  pm_log_enable       = false
  # The provider's root-wide check assumes cluster-admin-style grants.
  # The API still enforces the separately verified exact-path token ACLs.
  pm_minimum_permission_check = false
  pm_parallel                 = 2
  pm_timeout                  = 1800
}

module "debian13_node" {
  source   = "../../modules/proxmox-vm"
  for_each = var.nodes

  name        = each.key
  vm_id       = each.value.vm_id
  template_id = each.value.template_id
  target_node = each.value.target_node
  description = format("Kubernetes %s / %s; managed by Terraform", var.cluster_name, each.value.role)
  cpu         = { cores = each.value.cores }
  memory_mib  = each.value.memory_mib
  network     = { bridge = each.value.bridge, vlan_id = each.value.vlan_id }
  disks = {
    scsi0 = {
      storage  = each.value.storage
      size_gib = local.node_boot_disk_gib[each.key]
      format   = "raw"
      # Advertise nonrotational media to Kubernetes guests.
      ssd = true
    }
  }
  cloud_init = {
    drive_slot      = "ide0"
    storage         = each.value.storage
    username        = var.bootstrap_user
    ssh_public_keys = var.ssh_public_keys
    ipv4            = { mode = "static", address = each.value.ipv4_cidr, gateway = each.value.gateway }
    dns_servers     = var.dns_servers
  }
  power_state      = var.start_nodes ? "running" : "stopped"
  qemu_guest_agent = true
  protection       = true
}

output "nodes" {
  value = {
    for name, vm in module.debian13_node : name => {
      vm_id       = vm.vm_id
      target_node = vm.target_node
      ipv4        = split("/", var.nodes[name].ipv4_cidr)[0]
      role        = var.nodes[name].role
      disk_gib    = local.node_boot_disk_gib[name]
      boot_ssd    = vm.disk_ssd_emulation["scsi0"]
    }
  }
}
