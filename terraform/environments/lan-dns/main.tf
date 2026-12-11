provider "proxmox" {
  endpoint = "https://10.42.0.65:8006"
  insecure = false
}

variable "ssh_public_key" {
  type = string
}

locals {
  nodes = {
    lan-dns-01 = { host = "pve-03", vmid = 255, ip = "10.42.0.253", mac = "02:42:00:00:00:fd" }
    lan-dns-02 = { host = "pve-04", vmid = 256, ip = "10.42.0.254", mac = "02:42:00:00:00:fe" }
  }
  domain               = "local.sinlessindustries.com"
  private_docs_address = "10.42.0.247"
}

resource "terraform_data" "seed" {
  for_each = local.nodes
  triggers_replace = [
    filesha256("${path.module}/user-data.tftpl"),
    filesha256("${path.module}/seed.sh"),
    each.value.mac, each.value.ip, var.ssh_public_key, local.domain, local.private_docs_address
  ]
  provisioner "local-exec" {
    working_dir = path.module
    command     = "bash seed.sh"
    environment = {
      VM_NAME = each.key
      VM_IP   = each.value.ip
      VM_MAC  = each.value.mac
      USER_DATA = templatefile("${path.module}/user-data.tftpl", {
        ssh_public_key = var.ssh_public_key
        ip             = each.value.ip
        domain         = local.domain
        docs_ip        = local.private_docs_address
      })
    }
  }
}

resource "proxmox_virtual_environment_file" "seed" {
  for_each     = local.nodes
  node_name    = each.value.host
  datastore_id = "local"
  content_type = "iso"
  source_file {
    path = "${path.module}/../../../.local/lan-dns/${each.key}-seed.iso"
  }
  depends_on = [terraform_data.seed]
}

resource "proxmox_virtual_environment_vm" "dns" {
  for_each      = local.nodes
  node_name     = each.value.host
  vm_id         = each.value.vmid
  name          = each.key
  description   = "LAN-only independent PowerDNS resolver managed by Terraform"
  tags          = ["dns", "terraform"]
  started       = true
  on_boot       = true
  protection    = true
  boot_order    = ["scsi0"]
  scsi_hardware = "virtio-scsi-pci"

  cpu { cores = 1 }
  memory { dedicated = 1024 }
  disk {
    datastore_id = "local-lvm"
    import_from  = "local:import/debian-13-genericcloud-amd64-20261209-2687.qcow2"
    interface    = "scsi0"
    size         = 8
  }
  cdrom {
    interface = "ide2"
    file_id   = proxmox_virtual_environment_file.seed[each.key].id
  }
  network_device = [{
    bridge       = "vmbr0", model = "virtio", mac_address = each.value.mac
    disconnected = false, enabled = true, firewall = false
    mtu          = null, queues = null, rate_limit = null, trunks = null, vlan_id = null
  }]
  lifecycle {
    prevent_destroy = true
  }
}

output "resolvers" {
  value = { for name, n in local.nodes : name => n.ip }
}
