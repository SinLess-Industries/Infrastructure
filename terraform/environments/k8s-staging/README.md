# k8s-staging

Independent Talos staging cluster on PVE-04: VM 258 is the original
control plane (2 vCPU, 4 GiB RAM, 32 GiB disk); VM 259 is the worker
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
