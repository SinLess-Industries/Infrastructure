variable "enable_control_plane_02" {
  description = "Provision an SSD-backed staging peer in Talos maintenance mode."
  type        = bool
  default     = false
}

variable "control_plane_02_ip" {
  description = "Verified staging peer IPv4. Keep null until the staged quorum join is authorized and the existing etcd member is stable."
  type        = string
  default     = null
  validation {
    condition     = var.control_plane_02_ip == null ? true : can(cidrhost("${var.control_plane_02_ip}/32", 0))
    error_message = "Use the verified staging peer IPv4 address."
  }
}

module "control_plane_02" {
  count  = var.enable_control_plane_02 ? 1 : 0
  source = "../../modules/proxmox-vm"
  vm = {
    name          = "talos-staging-cp-02"
    node_name     = "pve-01"
    vm_id         = 260
    description   = "SSD-backed control-plane peer for k8s-staging only"
    tags          = ["talos", "k8s-staging"]
    started       = true
    on_boot       = true
    protection    = true
    cores         = 2
    cpu_type      = "host"
    memory_mib    = 3072
    machine       = "q35"
    efi_datastore = "local-lvm"
    boot_order    = ["scsi0", "ide2"]
    disks         = [{ datastore_id = "local-lvm", size_gib = 32 }]
    iso           = { file_id = "local:iso/talos-v1.12.6-amd64.iso" }
    networks      = [{ bridge = "vmbr0", mac_address = "02:51:60:00:01:02" }]
  }
}

resource "talos_machine_configuration_apply" "control_plane_02" {
  count                       = var.enable_control_plane_02 && var.control_plane_02_ip != null && var.node_ip != null ? 1 : 0
  node                        = var.control_plane_02_ip
  endpoint                    = var.control_plane_02_ip
  client_configuration        = talos_machine_secrets.staging["staging"].client_configuration
  machine_configuration_input = data.talos_machine_configuration.staging["staging"].machine_configuration
  config_patches = [
    yamlencode({
      machine = {
        install    = { disk = "/dev/sda", image = "ghcr.io/siderolabs/installer:${local.talos_version}" }
        nodeLabels = { "sinlessindustries.com/environment" = "staging" }
        kubelet    = { extraConfig = { serverTLSBootstrap = true } }
        network    = local.staging_vip_network["02"]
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
    yamlencode({ apiVersion = "v1alpha1", kind = "HostnameConfig", hostname = "talos-staging-cp-02", auto = "off" })
  ]
  depends_on = [module.control_plane_02]
}
