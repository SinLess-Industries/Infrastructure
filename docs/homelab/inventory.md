# Homelab inventory

The [root inventory](../../ansible/inventory/all.yaml) contains groups, not hosts. Add only the inventory sources you mean to inspect. Do not interpret membership as permission to change a host.

- [Proxmox](../../ansible/inventory/homelab/proxmox.yml): PVE-01, PVE-02, and PVE-03 are recorded as members. Setup, creation and join target groups are empty. Treat the join seed and pinned fingerprint as inputs to verify before any future join.
- [Kubernetes production](../../ansible/inventory/homelab/kubernetes-production.yaml): six planned Talos VMs, one of each role per physical host. These are not SSH targets. Proposed static addresses require DHCP exclusion or reservation. API and app VIPs remain unset.
- [Example targets](../../ansible/inventory/homelab/hosts.example.yml): empty groups for testing and explicit enrollment.
- [Development](../../ansible/inventory/homelab/dev.yaml) and [DNS](../../ansible/inventory/homelab/dns.yaml): separate imports, not automatically included. Verify their records before use.

PVE-02 is a nested NixOS guest. Its eight previously observed LVM-thin pools are local, not redundant. Verify autostart, bridge and disks after a planned desktop reboot before relying on it. The Wazuh manager is a standalone pilot on PVE-03; nothing in this rebuild changes it. This is a map of available inventory files, not a fresh scan of the cluster.
