# LAN DNS
Two independent Debian 13 PowerDNS Recursors, VM 255 at 10.42.0.253 on PVE-03
and VM 256 at 10.42.0.254 on PVE-04. Each serves the same narrow private zone,
local.sinlessindustries.com, pointing to the private Gateway at 10.42.0.247.
Other names use DNSSEC-validating recursion. Clients must be on 10.42.0.0/24.
The DNS service has no public routes. UniFi remains the DHCP server.

## Provisioning
Pre-stage the official Debian 13 genericcloud amd64 build 20261209-2687
on both nodes as local:import/debian-13-genericcloud-amd64-20261209-2687.qcow2.
Verify SHA-512:
5edd7292735159fc16780bd3a4316e35a3efd1cfd0bf4f8696ebb59142c764d793a4b274bbae704c7cf63b8de8dc8bff03ac8ec2c4f6e1d5e7bd0d13607afb9b

Run Terraform from the repo with its dedicated R2 state key, the scoped
SOPS Proxmox credential, Proxmox CA trust, and TF_VAR_ssh_public_key.
The NoCloud seed images are generated with mkisofs under the Git-ignored
.local tree. The cloud-init configuration is first boot only: after initial
deployment apply later zone changes to both guests with managed configuration
and reload PowerDNS. Do not assume changing seed media updates a running guest.

## Rollout
Query both DNS IPs explicitly for the private name and an Internet name over
both UDP and TCP. Confirm the HTTPS response using the LAN CA. Verify one
resolver continues to answer while the other stops, then restore it.
Do not change LAN DHCP until both pass. For LAN use advertise both private
resolvers, not a public resolver as secondary. Set the previous DHCP DNS
back if clients fail; lease renewal makes the rollback visible.
