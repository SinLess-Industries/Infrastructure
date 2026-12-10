# Production Talos on Proxmox

This Terraform root provisions Talos VMs on **pve-01, pve-02 and pve-03**, configures them with static IPv4 addresses and labels, bootstraps etcd once, and exposes a sensitive kubeconfig output. Flux owns in-cluster apps. The [Talos Proxmox guide](https://docs.siderolabs.com/talos/v1.11/platform-specific-installations/virtualized-platforms/proxmox) documents the initial ISO boot and hardware settings.

Provider versions and source addresses live in [terraform/providers.tf](../../providers.tf). The neighboring symlink loads that file into this root because Terraform does not load parent directories. PVE's HTTPS connection requires a trusted certificate and a scoped API token.

## Before first apply

- One control-plane VM per physical host gives etcd a quorum of two if any single host goes down, provided the other two and their network stay healthy. Workers stay on pve-02 and pve-03. This does not make application storage highly available by itself. Verify pve-02 desktop reboot and disk persistence before relying on it for production.
- Compare production.tfvars.example with current cluster allocations. Reserve each VM address in UniFi for its listed MAC so it can boot the ISO via DHCP; Talos then keeps the same address statically. Exclude the API VIP from DHCP. This existing LAN DHCP pool contains the candidate addresses. Confirm all six VM IDs are free, the bridge passes guest MACs/VIP traffic, and no IP overlaps another inventory. Do not use the app VIP or assign one of these addresses twice.
- Place the verified metal-amd64 ISO for the configured Talos release on all three hosts. Confirm boot datastore and VM disk capacity and verify version compatibility; first boot falls through from the blank system disk to ISO, then boots the installed system from disk. Validate the controller and /dev/sda on a test VM before production.
- Terraform tasks use [SOPS-encrypted credentials](../../credentials/README.md) for R2 and Proxmox. Keep the age identity and GPG private key outside Git. This root uses a distinct, locked R2 key. **The state contains Talos credentials and kubeconfig**: restrict all bucket access and keep a protected recovery copy. SOPS does not encrypt Terraform state by itself. Saved plans are sensitive too.
- Copy production.tfvars.example to production.tfvars and set network_verified only after verification. Do not put secrets in this file. Run task k8s-prod:init then task k8s-prod:plan. Review that only intended new resources are proposed before issuing a separately approved apply with the same inputs and credentials. Do not use -auto-approve.
- The initial Talos configuration disables the built-in CNI. Kubernetes nodes will not become Ready until you install Cilium. Bootstrap Cilium separately using the VIP kubeconfig; use Flux for the subsequent platform stack. Do not count the cluster as ready until nodes, pods, and storage pass health checks.

Offline schema and topology tests: task k8s-prod:check. These tests do not contact Proxmox or R2.

## Bootstrap existing VMs

Once the six VMs exist, verify the static assignments and VIP exclusion, check
that each VM's maintenance API is reachable at its assigned address (TCP 50000),
and set `network_verified = true` in local `production.tfvars`. Run
`task k8s-prod:bootstrap`. The task plans first and refuses any VM changes or
resource replacements before applying the saved Talos-only plan. Terraform
pushes configuration to all six machines, then bootstraps etcd once on the
designated control-plane node and retrieves the kubeconfig.

Run `task k8s-prod:kubeconfig` afterward. It writes an encrypted copy under
`secret-configs/` and merges into the desktop's `~/.kube/config` without
replacing conflicting entries. Keep that local file private. Install Cilium
before expecting nodes to report Ready.
