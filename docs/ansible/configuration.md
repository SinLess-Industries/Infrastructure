# Ansible configuration reference

These files express policy. No role consumes them automatically yet, and guard flags must be enforced by the future role rather than assumed from YAML.

| Source | What it describes |
| --- | --- |
| [Shared Ansible defaults](../../ansible/group_vars/all/ansible.yaml) | Controller paths, bootstrap user and optional verified Proxmox HTTPS endpoint. API token paths are local only. |
| [Chrony](../../ansible/group_vars/all/chrony.yaml), [NTP](../../ansible/group_vars/all/ntp.yaml) | Four stratum 1 upstreams, no public pool fallback, UTC display default for consumers of the generic vars. Explicit LAN serving only. |
| [Groups](../../ansible/group_vars/all/groups.yaml), [access](../../ansible/config/access.yaml), [users policy](../../ansible/group_vars/all/users.yaml) | Baseline group names and reference accounts. No automatic privilege grants. Keep group definitions aligned until one source is selected. |
| [Package profiles](../../ansible/group_vars/all/packages.yaml) | Linux guest packages, an Ubuntu security profile, and opt-in agents, runtimes and VM tools. Not a service setup plan. |
| [SSH](../../ansible/group_vars/all/ssh.yaml), [Zsh](../../ansible/group_vars/all/zsh.yaml) | Opt-in policy and shell configuration. Separate CAs, strict host verification, SinLess Industries banner, Nano, optional Starship. Review the separate [plugin vars](../../ansible/group_vars/zsh/plugins.yaml) before using them. |
| [Proxmox vars](../../ansible/group_vars/proxmox) | Cluster, network, DNS, storage, certificates and API access policy. Inspection defaults; current members come from inventory. |
| [Kubernetes vars](../../ansible/group_vars/kubernetes) | Talos/Flux ownership, production control-plane and worker policies and planned labels. No deployment wiring. |
| [Wazuh vars](../../ansible/group_vars/wazuh) | Single-node detection-only pilot planning; no rollout, enrollment, blocking or external integrations. |

See [how variables are loaded](../../ansible/README.md#inventory) and [template blockers](template-status.md). The separate dev and DNS inventories should be reviewed before combining with other sources.
