# Kubernetes bootstrap handoff

**Status, 2026-12-20:** Bootstrap paused by request and will be redesigned. No RKE2 packages were installed, no Kubernetes services were started, and no Flux or app manifests were applied.

## Verified infrastructure

Terraform configured then powered on these five existing Debian 13 VMs with in-place plans. No VMs were replaced. Automatic startup on hypervisor boot remains disabled. Cloud-Init installed the existing SinLessDesktop **public** infrastructure key for `sinless777`. All five addresses and strict SSH logins were verified.

| VM | ID | Proxmox host | Static IP |
| --- | ---: | --- | --- |
| rke2-prod-cp-01 | 9100 | PVE01 | 10.42.0.235 |
| rke2-prod-cp-02 | 9101 | PVE03 | 10.42.0.236 |
| rke2-prod-cp-03 | 9102 | PVE04 | 10.42.0.237 |
| rke2-prod-wk-01 | 9110 | PVE03 | 10.42.0.238 |
| rke2-prod-wk-02 | 9111 | PVE04 | 10.42.0.239 |

- Terraform state is in the Kubernetes stack's R2 path. Its Proxmox token has only the needed non-propagating `Sys.Audit` at `/`; VM write access remains scoped to the selected resources. The original failed create left all five instances tainted; the flags were cleared after saving an encrypted state copy, followed by successful configuration and power-on applies.
- The five IPs did not respond to ping or ARP and had no matching UniFi client or reservation when checked. They are **not reserved** and are within the UniFi DHCP pool (`10.42.0.6–10.42.0.239`). The existing five-address exception was explicitly approved for startup. Reserve/exclude those addresses before treating the addressing as permanent; don't mark them reserved in Ansible without checking.
- Gateway: `10.42.0.1`. LAN DNS: BIND primary `10.42.0.253`, secondary `10.42.0.254`. Both retained the original private zone; signed app-zone updates replicated, and the app key could not write to the infrastructure zone. Old PowerDNS VMs 255 and 256 and their 15 exact PBS snapshots were deleted. The private ExternalDNS example is suspended and not deployed.
- Proposed cluster networks already in Ansible: pod `10.244.0.0/16`, service `10.43.0.0/16`, cluster DNS `10.43.0.10`. They have not been deployed.

## Resume points

1. **Shell:** `Ansible/playbooks/configure-kubernetes-guest-shell.yaml` was attempted with the verified five-VM inventory. Its first delegated assertion evaluated `ansible_connection` for localhost instead of the target; all five failed preflight with zero changes. On resumption, check the target's connection type through `hostvars[inventory_hostname]` and rerun with strict SSH host verification.
2. **Bootstrap:** Do not run the retired `deploy-kubernetes-prod.yaml` or its legacy 11-node configuration against these VMs. The old node role includes a root-filesystem task that can delete partitions. Design the new five-node bootstrap separately; leave disks and existing networks alone.
3. **Decisions to revisit before rollout:** RKE2 version and verified artifacts, stable private API/registration endpoint, CNI and ingress choice, certificate names, protected join tokens, control-plane/worker join order, and health gates. Don't deploy platform add-ons or the private docs site as part of the base bootstrap by default.

Project Cal was not touched.
