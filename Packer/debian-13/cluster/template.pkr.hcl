packer {
  required_plugins {
    proxmox = {
      version = "= 1.2.4"
      source  = "github.com/hashicorp/proxmox"
    }
  }
}

variable "endpoint" { type = string }
variable "api_token_id" {
  type      = string
  sensitive = true
}
variable "api_token_secret" {
  type      = string
  sensitive = true
}
variable "node" { type = string }
variable "vm_id" { type = number }
variable "vm_storage" { type = string }
variable "ssh_private_key_file" {
  type      = string
  sensitive = true
}
variable "seed_directory" { type = string }
variable "http_ip" { type = string }

source "proxmox-iso" "debian_13" {
  proxmox_url              = var.endpoint
  username                 = var.api_token_id
  token                    = var.api_token_secret
  insecure_skip_tls_verify = false

  node                 = var.node
  vm_id                = var.vm_id
  vm_name              = "debian-13-template-${var.node}"
  template_name        = "debian-13-template-${var.node}"
  template_description = "Debian 13.8 Cloud-Init template; Packer; scsi0 boot"
  bios                 = "seabios"
  cores                = 2
  memory               = 2048
  scsi_controller      = "virtio-scsi-single"
  boot                 = "order=scsi0;ide2"

  disks {
    type         = "scsi"
    disk_size    = "16G"
    storage_pool = var.vm_storage
    format       = "raw"
  }

  network_adapters {
    model  = "virtio"
    bridge = "vmbr0"
  }

  boot_iso {
    type         = "ide"
    index        = "2"
    iso_file     = "local:iso/debian-13.8.0-amd64-netinst.iso"
    iso_checksum = "sha256:3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e"
    unmount      = true
  }

  cloud_init                          = true
  cloud_init_disk_type                = "ide"
  cloud_init_storage_pool             = var.vm_storage
  cloud_init_disable_upgrade_packages = true
  qemu_agent                          = true

  boot_wait         = "9s"
  boot_key_interval = "12ms"
  boot_command = [
    "<esc><wait>",
    "auto priority=critical preseed/url=http://{{ .HTTPIP }}:{{ .HTTPPort }}/preseed.cfg ",
    "debian-installer/locale=en_US.UTF-8 keyboard-configuration/xkb-keymap=us ",
    "netcfg/choose_interface=auto hostname=packer-debian13 domain=local ",
    "fb=false debconf/frontend=noninteractive --- <enter>"
  ]

  http_directory       = var.seed_directory
  http_bind_address    = var.http_ip
  http_port_min        = 8802
  http_port_max        = 8820
  ssh_username         = "packerbuild"
  ssh_private_key_file = var.ssh_private_key_file
  ssh_timeout          = "16m"
}

build {
  sources = ["source.proxmox-iso.debian_13"]

  provisioner "shell" {
    script          = "${path.root}/seal-template.sh"
    skip_clean      = true
    execute_command = "chmod +x {{ .Path }}; sudo -n /bin/sh {{ .Path }} {{ .Path }}"
  }
}
