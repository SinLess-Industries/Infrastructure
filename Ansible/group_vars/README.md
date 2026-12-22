# Ansible variables

Inventory group names still determine scope. These files hold settings, not credentials; keep private material in existing local or encrypted stores.

- `all/controller/`: repository paths and controller/API bootstrap settings.
- `all/identity/`: account/group catalogs and their policy.
- `all/packages/`: runtime pins, the APT catalog, host package profiles, and installation policy.
- `all/ssh/`, `all/zsh/`, `all/time/`: SSH, interactive shell, and time synchronization.
- `dev/workstation/`: workstation profiles, game editors, packages, backups, and shell overrides.
- `kubernetes/defaults/` and `kubernetes/production/`: shared settings followed by production cluster, control-plane, and worker overrides.
- `packer/`: build paths, Proxmox targets, VM defaults, and Linux image definitions.
- `proxmox/`: host, cluster, certificates, networking, access and storage settings.

Numbered files load in order when Ansible reads a group directory. Playbooks that explicitly list `vars_files` still load the layers in their original order. Reusable role defaults live inside the roles, not in host overrides. The installer’s separate `scripts/configs/packages.yaml` is bootstrap-only and isn’t an Ansible profile.
