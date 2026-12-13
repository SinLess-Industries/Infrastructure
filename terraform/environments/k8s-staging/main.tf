variable "node_ip" {
  description = "Verified address of the staging VM. Leave null to provision only the VM."
  type        = string
  default     = null
  validation {
    condition     = var.node_ip == null ? true : can(cidrhost("${var.node_ip}/32", 0))
    error_message = "Use the staging VM's verified IPv4 address."
  }
}

locals {
  name          = "k8s-staging"
  hostname      = "talos-staging-01"
  talos_version = "v1.12.6"
  endpoint      = var.node_ip == null ? null : "https://${var.staging_ha_cutover ? var.staging_api_vip : var.node_ip}:6443"
  configured    = var.node_ip == null ? {} : { staging = var.node_ip }
}

module "node" {
  source = "../../modules/proxmox-vm"
  vm = {
    name          = local.hostname
    node_name     = "pve-02"
    vm_id         = 258
    description   = "Single-node Talos staging; independent from k8s-prod"
    tags          = ["talos", "k8s-staging"]
    started       = true
    on_boot       = true
    protection    = true
    cores         = 2
    cpu_type      = "host"
    memory_mib    = 4096
    machine       = "q35"
    efi_datastore = "pve02-disk06"
    boot_order    = ["scsi0", "ide2"]
    disks         = [{ datastore_id = "pve02-disk06", size_gib = 32 }]
    networks      = [{ bridge = "vmbr0", mac_address = "02:51:58:00:01:02" }]
  }
}

resource "talos_machine_secrets" "staging" {
  for_each      = local.configured
  talos_version = local.talos_version
  lifecycle { prevent_destroy = true }
}

data "talos_machine_configuration" "staging" {
  for_each           = local.configured
  cluster_name       = local.name
  cluster_endpoint   = local.endpoint
  machine_type       = "controlplane"
  machine_secrets    = talos_machine_secrets.staging[each.key].machine_secrets
  talos_version      = local.talos_version
  kubernetes_version = "v1.35.0"
}

resource "talos_machine_configuration_apply" "staging" {
  for_each                    = local.configured
  node                        = each.value
  endpoint                    = each.value
  client_configuration        = talos_machine_secrets.staging[each.key].client_configuration
  machine_configuration_input = data.talos_machine_configuration.staging[each.key].machine_configuration
  config_patches = [
    yamlencode({
      machine = {
        install    = { disk = "/dev/sda", image = "ghcr.io/siderolabs/installer:${local.talos_version}" }
        nodeLabels = { "sinlessindustries.com/environment" = "staging" }
        kubelet    = { extraConfig = { serverTLSBootstrap = true } }
        network    = local.staging_vip_network["01"]
        certSANs   = local.staging_api_sans
      }
      cluster = {
        allowSchedulingOnControlPlanes = true
        apiServer                      = { certSANs = local.staging_api_sans }
        network = {
          cni            = { name = "flannel" }
          podSubnets     = ["10.244.0.0/16"]
          serviceSubnets = ["10.97.0.0/16"]
        }
      }
    }),
    yamlencode({ apiVersion = "v1alpha1", kind = "HostnameConfig", hostname = local.hostname, auto = "off" })
  ]
  depends_on = [module.node]
}

resource "talos_machine_bootstrap" "staging" {
  for_each             = local.configured
  node                 = each.value
  endpoint             = each.value
  client_configuration = talos_machine_secrets.staging[each.key].client_configuration
  depends_on           = [talos_machine_configuration_apply.staging]
  lifecycle { prevent_destroy = true }
}

resource "talos_cluster_kubeconfig" "staging" {
  for_each             = local.configured
  node                 = each.value
  endpoint             = each.value
  client_configuration = talos_machine_secrets.staging[each.key].client_configuration
  depends_on           = [talos_machine_bootstrap.staging]
}

output "kubeconfig" {
  sensitive = true
  value     = try(talos_cluster_kubeconfig.staging["staging"].kubeconfig_raw, null)
}
output "api_endpoint" { value = local.endpoint }
