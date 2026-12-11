# Off-cluster Prometheus HA

| Collector | Guest | Address | Grafana replica |
| --- | --- | --- | --- |
| Primary | VM 257 on PVE-01 | 10.42.0.251 | `pve01` |
| Replica | VM 254 on PVE-04 | 10.42.0.252 | `pve04` |

The two collectors have independent local TSDBs. Grafana Cloud deduplicates
shared scrapes with `cluster=homelab-offcluster-prometheus` and distinct
`__replica__` labels. Keep the existing `origin_prometheus` pair identifier
for dashboard selectors. Separate remote-write queues send each heartbeat
using a distinct cluster label, so both heartbeats remain visible. A healthy
heartbeat alone does not prove shared scrapes are reaching Grafana.

The Proxmox API exporter and hardware-capacity exporter now run directly on
PVE-01. The API exporter can fall back to the mTLS-protected exporter on VM
254. Capacity, disk, and security metrics still depend on their source hosts.
The MySQL and Minecraft jobs were already down before the migration. A
collector stop is not a physical host or network outage test.

## Build and recover

- VM definitions: [Prometheus Terraform environment](../../terraform/environments/prometheus/README.md).
  VM 257 uses the host CPU profile because the previous profile required AES,
  which PVE-01 did not expose. Both VMs are configured to start at host boot.
- Guest configuration: [Ansible collector guide](../../ansible/playbooks/prometheus.md).
  Keep host-specific inputs in SOPS and do not start two writers with the same
  replica label.
- VM 257 is in the nightly 02:30 Proxmox backup job on `homelab-pbs`. Its
  first successful backup was `vm/257/2026-12-11T21:25:08Z`.
- Restore to a disposable VM ID first. Disable start-on-boot and remove all
  NICs before booting the clone. Check the guest's Prometheus startup logs or
  loopback `/-/ready`. Never attach a clone to the LAN while it has the
  production IP and remote-write settings. CT 104 and CT 105 are retired;
  their retained PBS backups are historical only.

## Restore drill

On December 11, 2026, the VM 257 PBS snapshot was restored to test VM 9257
with no network adapter and automatic boot disabled. The recovered boot
logs show Prometheus loaded the TSDB and reported readiness at 21:28:59 UTC.
It could not reach Grafana or production targets. The isolated copy was
stopped after the test. For a future drill, disable remote write before
booting if testing on anything other than a physically disconnected guest.

## Failover test

On December 11, 2026, only Prometheus on VM 257 was stopped, with an automatic
restart queued. After its heartbeat stopped advancing, Grafana Cloud still
received fresh successful scrapes for Proxmox cluster and nodes, Vault/Consul,
capacity, disk health, and the security exporter while VM 254 kept writing.
The primary was restarted and both heartbeats resumed. Neither Proxmox host
was stopped.
