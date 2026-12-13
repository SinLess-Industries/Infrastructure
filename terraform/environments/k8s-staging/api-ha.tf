variable "staging_api_vip" {
  description = "Dedicated staging LAN API VIP. Set only after checking and reserving the address."
  type        = string
  default     = null
  validation {
    condition     = var.staging_api_vip == null ? true : can(cidrhost("${var.staging_api_vip}/32", 0))
    error_message = "Use a verified unused staging IPv4 address."
  }
}

variable "staging_ha_cutover" {
  description = "Point generated staging client and node configs at the VIP only after all three members and the VIP validate."
  type        = bool
  default     = false
  validation {
    condition = !var.staging_ha_cutover || (
      var.staging_api_vip != null && var.node_ip != null &&
      var.enable_control_plane_02 && var.enable_control_plane_03 &&
      var.control_plane_02_ip != null && var.control_plane_03_ip != null
    )
    error_message = "Verify all three control planes and the VIP before API cutover."
  }
}

locals {
  staging_api_sans = var.staging_api_vip == null ? [] : [var.staging_api_vip]
  staging_control_plane_macs = {
    "01" = "02:51:58:00:01:02"
    "02" = "02:51:60:00:01:02"
    "03" = "02:51:61:00:01:02"
  }
  staging_control_plane_ips = {
    "01" = var.node_ip
    "02" = var.control_plane_02_ip
    "03" = var.control_plane_03_ip
  }
  staging_vip_network = {
    for id, mac in local.staging_control_plane_macs : id => var.staging_api_vip == null || local.staging_control_plane_ips[id] == null ? null : {
      nameservers = ["10.42.0.253", "10.42.0.254"]
      interfaces = [{
        deviceSelector = { hardwareAddr = lower(mac) }
        dhcp           = false
        addresses      = ["${coalesce(local.staging_control_plane_ips[id], "0.0.0.0")}/24"]
        routes         = [{ network = "0.0.0.0/0", gateway = "10.42.0.1" }]
        vip            = { ip = var.staging_api_vip }
      }]
    }
  }
}
