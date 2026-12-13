variable "enable_control_plane_03" {
  description = "Provision an Additional staging peer in Talos maintenance mode."
  type        = bool
  default     = false
}

variable "control_plane_03_ip" {
  description = "Verified staging peer IPv4. Keep null until the staged quorum join is authorized and the existing etcd member is stable."
  type        = string
  default     = null
  validation {
    condition     = var.control_plane_03_ip == null ? true : can(cidrhost("${var.control_plane_03_ip}/32", 0))
    error_message = "Use the verified staging peer IPv4 address."
  }
}

variable "control_plane_03_attach_installer" {
  description = "Attach the Talos installer only for a new or explicitly recovering staging VM 261."
  type        = bool
  default     = false
}

module "control_plane_03" {
  count  = var.enable_control_plane_03 ? 1 : 0
  source = "../../modules/proxmox-vm"
  vm = {
    name          = "talos-staging-cp-03"
    node_name     = "pve-04"
    vm_id         = 261
    description   = "Additional control-plane peer for k8s-staging only"
    tags          = ["talos", "k8s-staging"]
    started       = true
    on_boot       = true
    protection    = true
    cores         = 2
    cpu_type      = "host"
    memory_mib    = 3072
    machine       = "q35"
    efi_datastore = "pve04-staging-ssd"
    boot_order    = var.control_plane_03_attach_installer ? ["scsi0", "ide2"] : ["scsi0"]
    iso           = var.control_plane_03_attach_installer ? { file_id = "local:iso/talos-v1.12.6-amd64.iso" } : null
    disks         = [{ datastore_id = "pve04-staging-ssd", size_gib = 32 }]
    networks      = [{ bridge = "vmbr0", mac_address = "02:51:61:00:01:02" }]
  }
}

resource "talos_machine_configuration_apply" "control_plane_03" {
  count                       = var.enable_control_plane_03 && var.control_plane_03_ip != null && var.node_ip != null ? 1 : 0
  node                        = var.control_plane_03_ip
  endpoint                    = var.control_plane_03_ip
  client_configuration        = talos_machine_secrets.staging["staging"].client_configuration
  machine_configuration_input = data.talos_machine_configuration.staging["staging"].machine_configuration
  config_patches = [
    yamlencode({
      machine = {
        install    = { disk = "/dev/sda", image = "ghcr.io/siderolabs/installer:${local.talos_version}" }
        nodeLabels = { "sinlessindustries.com/environment" = "staging" }
        kubelet    = { extraConfig = { serverTLSBootstrap = true } }
        network    = local.staging_vip_network["03"]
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
    yamlencode({ apiVersion = "v1alpha1", kind = "HostnameConfig", hostname = "talos-staging-cp-03", auto = "off" })
  ]
  depends_on = [module.control_plane_03]
}
