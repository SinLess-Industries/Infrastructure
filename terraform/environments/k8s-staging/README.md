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
