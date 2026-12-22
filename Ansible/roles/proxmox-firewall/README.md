# Proxmox | Firewall

Read-only proposal for Proxmox host-level rules. It does not replace the
cluster, host, or VM firewall configuration and never enables or reloads
the firewall. The rules use the native host firewall syntax shared by the
supported Proxmox backends; review the active backend before rollout.

Set `proxmox_firewall_management_sources` to the actual administration
CIDRs, and `proxmox_firewall_prometheus_sources` to the source CIDRs seen
by the hypervisors. Verify Pod egress/NAT before setting
`proxmox_firewall_prometheus_sources_verified`. An exporter restriction is
omitted, not guessed, without that verification. The proposed 9221 DROP
belongs after the approved exporter allow rules.

Do not change the default inbound policy using this proposal. Before a
separate live merge, check order against existing rules, preserve
Corosync, DNS and PBS traffic, verify SSH and console access, save the
existing rules, and establish a rollback window. Test one node at a time.
The enforce mode rejects both incomplete preconditions and direct
activation; there is deliberately no persistence or reload here.
