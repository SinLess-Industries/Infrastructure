# k8s-staging

Independent Talos staging cluster: VM 258 is the original control plane
(2 vCPU, 4 GiB RAM, 32 GiB NVMe-backed disk on PVE-02); VM 259 on PVE-04 is the worker
(4 vCPU, 8 GiB RAM, 48 GiB disk). This is not control-plane or host HA. No production Flux bundle, Kubernetes
credentials, storage, or ingress are shared. The VM is on the management LAN;
this is configuration isolation, not a private VLAN.

Terraform owns the VM, Talos bootstrap, and kubeconfig using the dedicated
R2 state key terraform-state/k8s-staging/terraform.tfstate. That state and the
saved plan contain privileged staging credentials. Never commit them.
The VM uses a dedicated Proxmox API token in
terraform/credentials/k8s-staging-proxmox.sops.yaml (ignored by Git).

From the repository root run task k8s-staging:init and task k8s-staging:plan.
Review the saved plan, then use task k8s-staging:apply. For fresh provisioning,
omit the node_ip input until Talos maintenance mode has a verified address.
The recorded staging.tfvars value is the current DHCP lease; reserve the
address in UniFi for 02:51:58:00:01:02 before relying on it after reboots.
Use the separate kubeconfig: kubectl --kubeconfig ~/.kube/k8s-staging get nodes.

The worker uses the same staging Talos cluster secrets and API, without
bootstrapping a second control plane. Its verified DHCP address is 10.42.0.67
for MAC 02:51:59:00:01:02. Keep the dedicated staging deploy token scoped to
VMs 258 and 259. No credentials or state belong in Git.

## Optional second control-plane VM

The optional SSD-backed peer is VM 260 on PVE-01. Enabling
`enable_control_plane_02` with no peer IP only provisions the VM; it does not
change etcd membership. Use a dedicated deployment credential scoped to the
new VM and the minimum storage/ISO audit access. Review a saved plan that
contains no changes to the existing guests, bootstrap, or production.

Do not join the peer while the original control plane is timing out. Verify
etcd health and a fresh recoverable snapshot first. Two etcd voters require
both nodes and do not tolerate a single failure. For availability, plan three
control-plane members across separate hosts and a staging API endpoint that
does not depend on the original node. The current endpoint is unchanged.

## Three-member staging control plane

The primary (258) is on PVE-02 NVMe. The optional peers are VM 260 on
PVE-01 and VM 261 on PVE-04's dedicated Kingston SSD datastore
(`pve04-staging-ssd`, node-local LVM). The existing staging worker and
production guests are not moved. VM 261 previously ran on PVE-03's
rotating storage; the three voting peers remain on separate hosts.
The datastore must already exist before provisioning. For a fresh VM 261
installation only, set `control_plane_03_attach_installer = true` until
Talos is installed; leave it false for the running VM.

1. Verify a new staging etcd snapshot and copy it off all three target hosts.
2. Confirm two fixed peer leases and a vacant same-subnet API VIP outside
   the DHCP pool. Reserve them before assigning the VIP.
3. Plan both VM creations with the peer IPs and VIP unset. Review for only
   those two creates; do not accept replacement of the existing VM or state.
4. Verify each maintenance VM by MAC and IP. Enable the VIP and server SANs
   on the existing control plane via a reviewed config patch; preserve its
   Talos image extensions, Longhorn mounts, API identity, and current endpoint.
5. Join the peers without bootstrapping etcd again. Join the second peer as
   soon as the first is healthy. Do not leave a two-voter topology as the
   finished result. Verify three voting members and all API endpoints.
6. Only then enable staging_ha_cutover and selectively review Talos changes.
   Validate the VIP with the staging CA; avoid making any unrelated current
   machine-config changes. Test loss of one staging control plane after all
   three members are healthy and back up again.


Live staging HA addresses: 10.42.0.66 (PVE-02), 10.42.0.70 (PVE-01),
10.42.0.71 (PVE-04), and shared API https://10.42.0.4:6443. The peer
addresses changed once between ISO boot and installation; their Talos
configuration pins the post-install addresses. Keep these addresses out of
other allocations, including DHCP assignment. Confirm current DHCP
reservations/exclusions in UniFi before reusing or expanding the DHCP pool.

The VM and initial join resources are in staging Terraform state. The live
endpoint and address migration were applied by narrow Talos patches to
preserve node-local settings. Do not apply a full Terraform plan that wants
to undo live Talos extensions, storage mounts, or other unrelated drift.
