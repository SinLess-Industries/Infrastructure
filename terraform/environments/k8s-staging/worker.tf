variable "worker_ip" {
  description = "Verified DHCP address of the new staging worker; null until first boot."
  type        = string
  default     = null
  validation {
    condition     = var.worker_ip == null ? true : can(cidrhost("${var.worker_ip}/32", 0))
    error_message = "Use only the verified staging worker IPv4 address."
  }
}

module "worker" {
  source = "../../modules/proxmox-vm"
  vm = {
    name          = "talos-staging-worker-01"
    node_name     = "pve-04"
    vm_id         = 259
    description   = "Terraform-managed worker for k8s-staging, independent of production"
    tags          = ["talos", "k8s-staging"]
    started       = true
    on_boot       = true
    protection    = true
    cores         = 4
    cpu_type      = "host"
    memory_mib    = 8192
    machine       = "q35"
    efi_datastore = "local-lvm"
    boot_order    = ["scsi0", "ide2"]
    disks         = [{ datastore_id = "local-lvm", size_gib = 48 }]
    iso           = { file_id = "local:iso/talos-v1.12.6-amd64.iso" }
    networks      = [{ bridge = "vmbr0", mac_address = "02:51:59:00:01:02" }]
  }
}

data "talos_machine_configuration" "worker" {
  count              = var.worker_ip == null ? 0 : 1
  cluster_name       = local.name
  cluster_endpoint   = local.endpoint
  machine_type       = "worker"
  machine_secrets    = talos_machine_secrets.staging["staging"].machine_secrets
  talos_version      = local.talos_version
  kubernetes_version = "v1.35.0"
}

resource "talos_machine_configuration_apply" "worker" {
  count                       = var.worker_ip == null ? 0 : 1
  node                        = var.worker_ip
  endpoint                    = var.worker_ip
  client_configuration        = talos_machine_secrets.staging["staging"].client_configuration
  machine_configuration_input = data.talos_machine_configuration.worker[0].machine_configuration
  config_patches = [
    yamlencode({
      machine = {
        install    = { disk = "/dev/sda", image = "ghcr.io/siderolabs/installer:${local.talos_version}" }
        nodeLabels = { "sinlessindustries.com/environment" = "staging" }
        kubelet = {
          extraConfig = { serverTLSBootstrap = true }
          extraMounts = [
            { source = "/var/lib/staging-longhorn-fixture", destination = "/var/lib/staging-longhorn-fixture", type = "bind", options = ["bind", "rshared", "rw"] },
            { source = "/var/lib/staging-netbox-fixture", destination = "/var/lib/staging-netbox-fixture", type = "bind", options = ["bind", "rw"] }
          ]
        }
      }
      cluster = {
        network = {
          cni            = { name = "flannel" }
          podSubnets     = ["10.244.0.0/16"]
          serviceSubnets = ["10.97.0.0/16"]
        }
      }
    }),
    yamlencode({ apiVersion = "v1alpha1", kind = "HostnameConfig", hostname = "talos-staging-worker-01", auto = "off" })
  ]
  depends_on = [module.worker]
}
