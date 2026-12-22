# Proxmox | Audit logging

The default renders a read-only plan. Explicitly set
`proxmox_audit_logging_apply: true` to install auditd and manage one rule
fragment only. The role watches writes and attribute changes to reviewed local
account, sudo, SSH and system service paths. It does not trace every command or
add a watch to the Proxmox cluster filesystem: use Proxmox task logs for cluster
operations. Authentication results remain available in the local journal.
No global audit policy (deletion, panic, or immutability) is imposed.

Off-host forwarding is off by default and separate from production Kubernetes.
To opt in: choose a reviewed receiver outside the hypervisors, preinstall
`rsyslog` and `rsyslog-gnutls`, verify its TLS identity and CA, set
`proxmox_audit_remote_receiver`, and explicitly set both
`proxmox_audit_remote_external_verified` and `proxmox_audit_remote_apply`.
The separate unit reads only the audit log, tails from initial start, and uses
TCP/TLS with peer-name verification and a bounded spool. Audit events can
contain sensitive process and path metadata: use a restricted collector.
Changing the Ansible opt-in to false stops Ansible managing the unit; to stop
previously configured forwarding, explicitly disable and stop
`proxmox-audit-forward.service`. Nothing sends logs during check mode.
