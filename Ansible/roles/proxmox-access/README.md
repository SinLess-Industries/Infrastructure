# Proxmox | Access

Run on the designated writer only, with a quorate cluster and the controller
SSH login already authorized. In check mode, the role reads the live ACL
inventory and previews changes; there are no writes.

The shared Ansible identity catalog supplies the operator name and comment.
The role creates or grants `sinless777@pve` the built-in `Administrator`
role at `/` with propagation. `root@pam` keeps its built-in authority and
is not modified. A new Proxmox-local operator account needs separate password
and MFA enrollment by the operator; no password is manufactured by this role.

Use the selector lists in the role defaults to opt into named custom roles,
groups, or service accounts defined in the existing `group_vars/proxmox`
catalogs. Their permission dependencies must also be explicitly selected.
Existing role definitions are checked and conflicting privilege drift is a
hard stop, not an implicit rewrite. Grants and memberships are additive.
No user, role, group or token is deleted; no token, Linux account or sudo rule
is created. Existing disabled accounts are not re-enabled.
