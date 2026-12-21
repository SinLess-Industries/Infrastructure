# Desktop dock

The ordered launcher IDs are in `group_vars/dev/workstation/65-desktop-dock.yaml`.
Only GNOME Shell favorites are managed: no apps are installed or uninstalled,
and dock position, size and workspaces are untouched.

From `Ansible/` as the desktop user:

    .venv/bin/ansible-playbook -i inventory/dev.yaml playbooks/configure-desktop-dock.yaml

Use `--check` for a preview. The role is also in the workstation playbook
with the `desktop-dock` tag.
