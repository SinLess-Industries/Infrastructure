# Private BIND pair

- `lan-dns-01` (10.42.0.253, Proxmox VM 255) is the proposed writable primary.
- `lan-dns-02` (10.42.0.254, Proxmox VM 256) is the proposed secondary.
- Keep both client resolver IPs; don't modify DHCP. A primary outage prevents writes, not queries to the secondary while its zone remains within SOA expiry.
- The existing PowerDNS Recursors are still live. This playbook renders configs locally on staging port 1053; it doesn't install BIND or change existing services.

## Migration gates

1. Verify trusted administrative access to both DNS VMs and the OS package/service paths. Export the full current private host zone and any reverse zones, forwarding rules and local overrides. Save an encrypted backup of both servers' DNS configuration; reconcile any differences before converting. Verify the private app subzone is not already in use. Don't replace the existing parent zone with an empty zone.
2. Generate separate TSIG keys for primary-to-secondary transfers and Kubernetes updates. Keep them in SOPS, render as root-only BIND-readable includes, and never print them. The transfer key is shared by the two BIND servers; the Kubernetes key lives only on the primary and in the cluster. Seed the app zone and delegate it from the parent to both DNS VMs; keep static host/reverse records managed through Ansible. The dynamic app zone and its journal are written by BIND, not overwritten by Ansible.
3. Validate both configurations and all zone files with `named-checkconf -z` and `named-checkzone`. Run both BIND instances on a non-production port and test signed transfers, matching SOA serials, internal/external resolution, unsigned transfer denial, and rejection of a Kubernetes-key write to the parent. Confirm recursion isn't reachable from an untrusted network. If non-LAN Kubernetes client sources need DNS, allow their verified source addresses explicitly.
4. Once those gates pass, cut over with Ansible, secondary first, then primary. Verify UDP/TCP port 53, forward and reverse records, recursion, and rollback before moving to the next node. Keep the old PowerDNS config and ability to restart it. Do not change any other guest. An unauthenticated AXFR from the desktop was not available; trusted admin/export is required.
5. Once the cluster is ready, use a **separate** private ExternalDNS release with RFC 2136, only the app subzone, a distinct TXT owner, upsert-only initially, and explicit private records. The existing Cloudflare ExternalDNS release stays independent. The Kubernetes TSIG key can read the app zone by transfer but can update only app-zone A/AAAA/CNAME/TXT records. Confirm unauthorized queries/updates fail before enabling reconciliation. A private record for private-docs is not an authentication control.

Reference: [BIND administration](https://bind9.readthedocs.io/) and [Kubernetes ExternalDNS RFC 2136](https://kubernetes-sigs.github.io/external-dns/latest/docs/tutorials/rfc2136/).

## Replacement workflow

Stage and boot only one fresh Debian 13 VM at a DHCP address before the role takes its production address. Verify its SSH fingerprint through QEMU Guest Agent, pin it, and test all backed-up record sets and recursion before running the matching handover playbook. The handovers do not delete disks: they save the original powered-off VM as rollback until both replacements and signed replication pass. Do not run the primary handover while the secondary handover or any rollback is in progress.

- Secondary: original VM 256 on PVE04, replacement VM 9256. Bootstrap from the verified static zone before moving .254; keep .253 active.
- Primary: original VM 255 on PVE03, replacement VM 9255. Stage the private child zone and TSIG policy separately before moving .253; keep .254 active.
- After both addresses are verified, turn the .254 bootstrap copy into a real signed secondary with `enable-bind-signed-replication.yaml`. Use `verify-bind-signed-replication.yaml` to check scoped app updates, rejection in the host zone, and cleanup.
- Store the two distinct TSIG credentials in `group_vars/dns-bind-secrets.sops.json`. Only the transfer key goes on the secondary; only the update key may be furnished to the private Kubernetes controller.
- Never delete the stopped originals until signed transfer, updates and restart behavior are verified. Verify backups and keep them separately.
