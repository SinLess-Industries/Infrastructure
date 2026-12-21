# Unified RKE2 bootstrap

Use one Ansible entry point, `Ansible/playbooks/deploy-rke2-unified.yaml`. It compiles Ansible's five-node layout, runs or reviews Terraform first, then prepares confirmed guests with the `production_server` package profile and shared shell. RKE2 starts on the first control-plane node, then the remaining control-plane nodes join serially, then the workers join. The final check requires exactly five Ready nodes. This workflow does not resize/delete partitions, reset existing clusters, expose services, or install platform manifests.

## Variables

- `Ansible/group_vars/kubernetes/proxmox-stack.yaml` owns the VM placement, sizing, static addresses, DNS servers and public SSH key. Roles are 3 control planes and 2 workers.
- `Ansible/group_vars/kubernetes/defaults/20-versions-and-network.yaml` owns pod `10.244.0.0/16`, service `10.43.0.0/16`, and CoreDNS `10.43.0.10`.
- `Ansible/group_vars/kubernetes/rke2-bootstrap.yaml` owns the pinned stable RKE2 version and hashes, the first server, Cilium, no bundled ingress, the private registration address, API port, TLS SANs, snapshot schedule/retention, and the production package profile.
- Initial private endpoint: API `https://10.42.0.235:6443`, registration `https://10.42.0.235:9345`. This is cp-01, not a high-availability address. A private load balancer or reserved VIP is a future change and must be independently verified before replacing this setting.
- The static IPs are still in the DHCP pool. The earlier one-time authorization to power on did not reserve them. Bootstrap requires verified reservations/exclusions or a deliberate `rke2_bootstrap.allow_current_unreserved_ip_layout` override in the reviewed configuration.

## Modes

From `Ansible/`, run the same playbook with one of these modes:

```sh
ansible-playbook -i localhost, playbooks/deploy-rke2-unified.yaml
ansible-playbook -i localhost, playbooks/deploy-rke2-unified.yaml -e rke2_workflow_mode=plan
ansible-playbook -i localhost, playbooks/deploy-rke2-unified.yaml -e rke2_workflow_mode=preflight
```

- Default `validate`: local variables and topology only; no infrastructure writes and no guest connection.
- `plan`: generate a saved Terraform plan in the private controller working directory; no apply or guest connection.
- `preflight`: strict SSH and read-only guest identity/OS/network/swap checks; no installs, config changes or RKE2 startup. Active swap is reported; approved apply disables it with an fstab backup and without removing partitions. A configured, loaded SSH key is required on the controller.
- `apply`: explicitly approve the saved plan hash using `rke2_workflow_approved`, `rke2_reviewed_plan_dir`, and `rke2_reviewed_plan_sha256`. Set `rke2_join_secrets_file` to a SOPS-encrypted record with unique string fields `server_token` and `agent_token` (32+ URL-safe characters each). Do not commit plaintext tokens. The standard controller age identity must be available to SOPS.

`apply` will not replace or delete VMs or accept unrelated mutations. It can provision an all-new reviewed set, accept a verified no-op, or power on the exact current VMs. Power-on config preserves disabled hypervisor autoboot. Before guest preparation, independently verify the guest SSH host keys through Proxmox and supply `rke2_verified_known_hosts` if they are not already in the existing verified controller file. A new deployment stops before SSH if independent trust is missing. Use the same entry point on resumption with a freshly reviewed plan. There is no trust-on-first-use.

For a first-server failure, keep the VMs and datastore intact. Inspect the failure before resuming. A matching installed version and configuration can be reused; a different existing configuration, version, or unmanaged drop-in is rejected. Once running, back up etcd **and** the server token securely. Do not change a running cluster's CNI, join identity, or endpoint through this initial-bootstrap play.

Sources: [RKE2 HA and ports](https://docs.rke2.io/install/ha), [configuration reference](https://docs.rke2.io/reference/server_config), [join tokens](https://docs.rke2.io/security/token).
