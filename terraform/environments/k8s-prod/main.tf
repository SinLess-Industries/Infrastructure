provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = false
  # PROXMOX_VE_API_TOKEN is injected from a local SOPS file.
}

locals {
  network_prefix      = tonumber(split("/", var.management_network.cidr)[1])
  addresses           = concat([var.api_vip], [for n in values(var.nodes) : n.address])
  endpoint            = "https://10.42.0.5:6443"
  legacy_api_audience = "https://${var.api_vip}:6443"
}

resource "terraform_data" "preflight" {
  lifecycle {
    precondition {
      condition     = var.network_verified || var.stage_vms_only
      error_message = "Verify UniFi reservations, the API VIP and VM IDs before planning production. See README.md."
    }
    precondition {
      condition = (
        length(distinct(concat(local.addresses, [var.management_network.gateway]))) == length(local.addresses) + 1 &&
        alltrue([for address in concat(local.addresses, [var.management_network.gateway]) :
          try(cidrhost("${address}/${local.network_prefix}", 0) == cidrhost(var.management_network.cidr, 0) &&
            address != cidrhost(var.management_network.cidr, 0) &&
        address != cidrhost(var.management_network.cidr, -1), false)])
      )
      error_message = "Nodes, gateway and VIP must be distinct usable addresses on the same management subnet."
    }
  }
}

resource "proxmox_virtual_environment_vm" "node" {
  for_each = var.nodes

  name          = each.key
  node_name     = each.value.host
  vm_id         = each.value.id
  description   = "Talos production node managed by Terraform"
  tags          = ["talos", "k8s-prod", each.value.role]
  bios          = "ovmf"
  machine       = "q35"
  boot_order    = ["scsi0", "ide2"]
  scsi_hardware = "virtio-scsi-pci"
  started       = true
  on_boot       = true
  protection    = true

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
    floating  = 0
  }

  efi_disk {
    datastore_id      = each.value.storage
    type              = "4m"
    pre_enrolled_keys = false
  }

  disk {
    datastore_id = each.value.storage
    interface    = "scsi0"
    file_format  = "raw"
    size         = each.value.disk
  }

  dynamic "disk" {
    for_each = lookup(var.longhorn_pilot_disks, each.key, null) == null ? [] : [var.longhorn_pilot_disks[each.key]]
    content {
      datastore_id = disk.value.datastore
      interface    = "scsi1"
      file_format  = "raw"
      size         = disk.value.size_gib
    }
  }

  dynamic "disk" {
    for_each = var.longhorn_expansion_enabled && contains(keys(var.longhorn_pilot_disks), each.key) ? [var.longhorn_pilot_disks[each.key]] : []
    content {
      datastore_id = disk.value.datastore
      interface    = "scsi2"
      file_format  = "raw"
      size         = 40
    }
  }

  cdrom {
    interface = "ide2"
    file_id   = var.iso_file_ids[each.value.host]
  }

  network_device = [{
    bridge       = each.value.bridge
    model        = "virtio"
    mac_address  = each.value.mac
    disconnected = false
    enabled      = true
    firewall     = false
    mtu          = null
    queues       = null
    rate_limit   = null
    trunks       = null
    vlan_id      = null
  }]

  agent {
    enabled = false
  }

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [terraform_data.preflight]
}

resource "talos_machine_secrets" "cluster" {
  talos_version = var.talos_version

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.network_verified && !var.stage_vms_only
      error_message = "Verify all static IPs and disable stage_vms_only before configuring Talos."
    }
  }

  depends_on = [terraform_data.preflight]
}

data "talos_machine_configuration" "role" {
  for_each = toset(["controlplane", "worker"])

  cluster_name       = "k8s-prod"
  cluster_endpoint   = local.endpoint
  machine_type       = each.key
  machine_secrets    = talos_machine_secrets.cluster.machine_secrets
  talos_version      = var.talos_version
  kubernetes_version = var.kubernetes_version
}

resource "talos_machine_configuration_apply" "node" {
  for_each = var.nodes

  node                        = each.value.address
  endpoint                    = each.value.address
  apply_mode                  = each.key == "talos-prod-cp-03" ? "no_reboot" : "auto"
  client_configuration        = talos_machine_secrets.cluster.client_configuration
  machine_configuration_input = data.talos_machine_configuration.role[each.value.role].machine_configuration

  config_patches = concat([yamlencode({
    machine = {
      install = {
        disk  = "/dev/sda"
        image = contains(keys(var.longhorn_pilot_disks), each.key) ? "factory.talos.dev/installer/613e1592b2da41ae5e265e8789429f22e121aab91cb4deb6bc3c0b6262961245:${var.talos_version}" : "ghcr.io/siderolabs/installer:${var.talos_version}"
      }
      kubelet = merge({ extraConfig = { serverTLSBootstrap = true } }, contains(keys(var.longhorn_pilot_disks), each.key) ? {
        extraMounts = concat([{ destination = "/var/mnt/longhorn", type = "bind", source = "/var/mnt/longhorn", options = ["bind", "rshared", "rw"] }], var.longhorn_expansion_enabled ? [{ destination = "/var/mnt/longhorn-extra", type = "bind", source = "/var/mnt/longhorn-extra", options = ["bind", "rshared", "rw"] }] : [])
      } : {})
      nodeLabels = {
        "sinlessindustries.com/environment" = "production"
        "sinlessindustries.com/node-role"   = each.value.role == "controlplane" ? "control-plane" : "worker"
      }
      network = merge(contains(["talos-prod-cp-03", "talos-prod-worker-01", "talos-prod-worker-03"], each.key) ? {} : { nameservers = var.management_network.dns }, {
        interfaces = [merge({
          deviceSelector = { hardwareAddr = lower(each.value.mac) }
          dhcp           = false
          addresses      = ["${each.value.address}/${local.network_prefix}"]
          routes         = [{ network = "0.0.0.0/0", gateway = var.management_network.gateway }]
        }, each.value.role == "controlplane" ? { vip = { ip = var.api_vip } } : {})]
      })
    }
    cluster = {
      network = { cni = { name = "none" } }
      apiServer = {
        certSANs = ["10.42.0.5", var.api_vip]
        extraArgs = {
          api-audiences          = local.legacy_api_audience
          service-account-issuer = local.legacy_api_audience
        }
      }
    }
    }), yamlencode({
    apiVersion = "v1alpha1"
    kind       = "HostnameConfig"
    hostname   = each.key
    auto       = "off"
    })], contains(["talos-prod-cp-03", "talos-prod-worker-01", "talos-prod-worker-03"], each.key) ? [yamlencode({
    apiVersion  = "v1alpha1"
    kind        = "ResolverConfig"
    nameservers = [{ address = "1.1.1.1" }, { address = "9.9.9.9" }]
    })] : [], contains(keys(var.longhorn_pilot_disks), each.key) ? [yamlencode({
    apiVersion = "v1alpha1"
    kind       = "UserVolumeConfig"
    name       = "longhorn"
    provisioning = {
      diskSelector = { match = format("disk.dev_path == \"/dev/sdb\" && disk.size == %du", var.longhorn_pilot_disks[each.key].size_gib * 1073741824) }
      minSize      = "18GB"
      maxSize      = "20GB"
    }
    })] : [], var.longhorn_expansion_enabled && contains(keys(var.longhorn_pilot_disks), each.key) ? [yamlencode({
    apiVersion = "v1alpha1"
    kind       = "UserVolumeConfig"
    name       = "longhorn-extra"
    provisioning = {
      diskSelector = { match = "!system_disk && disk.transport == \"virtio\" && disk.size == 42949672960u" }
      minSize      = "38GB"
      maxSize      = "42GB"
    }
  })] : [])

  depends_on = [proxmox_virtual_environment_vm.node]
}

resource "talos_machine_bootstrap" "cluster" {
  node                 = var.nodes[var.bootstrap_node].address
  endpoint             = var.nodes[var.bootstrap_node].address
  client_configuration = talos_machine_secrets.cluster.client_configuration

  depends_on = [talos_machine_configuration_apply.node]

  lifecycle {
    prevent_destroy = true
  }
}

resource "talos_cluster_kubeconfig" "cluster" {
  node                 = var.nodes[var.bootstrap_node].address
  endpoint             = var.nodes[var.bootstrap_node].address
  client_configuration = talos_machine_secrets.cluster.client_configuration

  depends_on = [talos_machine_bootstrap.cluster]
}

output "api_endpoint" {
  value = local.endpoint
}

output "kubeconfig" {
  value     = talos_cluster_kubeconfig.cluster.kubeconfig_raw
  sensitive = true
}

output "vm_placement" {
  value = { for name, n in var.nodes : name => { host = n.host, id = n.id, role = n.role, address = n.address } }
}
