# Proxmox | Live Cluster Audit

Run `task ansible:audit-proxmox` from a controller with Ansible installed and
an authorized SSH key (SSH agent or `-- --private-key PATH`). The former
`ansible:configure-proxmox` entry point runs the same read-only audit.

The playbook verifies the current three nodes, membership, quorum,
management networking, and storage registrations. It does not configure the
network, create a cluster, join nodes, write disk metadata, reboot hosts,
or create credentials. The live-cluster variables describe what exists;
they are not fed into the old provisioning role.

The inventory pins Ed25519 host keys collected from each node's existing
trusted management session. If a host key changes, verify the replacement
from a trusted console before updating the pin. Do not disable SSH host key
checking to make an audit pass.

Legacy provisioning files remain for reference and other existing consumers.
The legacy storage phase is disabled by default and is not part of this
playbook. Build a separate, explicitly approved play for any future host
reinstall or disk provisioning. The current Proxmox network and installed
storage are not a validation of the old Kubernetes placement plan.
