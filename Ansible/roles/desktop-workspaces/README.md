# GNOME desktop workspaces

The ordered names are in `group_vars/dev/workstation/60-desktop-workspaces.yaml`.
This role sets the number of static workspaces and saves their names without
launching or assigning apps. With direct shortcuts enabled, Super+1 through
Super+5 select the workspaces in order and replace only the same dock app
accelerators. Existing non-conflicting shortcuts stay assigned. Setting
`workstation_workspace_jump_shortcuts: false` leaves bindings unmanaged.

From the repository's `Ansible` directory, run:

    .venv/bin/ansible-playbook -i inventory/dev.yaml playbooks/configure-desktop-workspaces.yaml

Add `--check` to preview. The main workstation playbook also includes this
role with the `desktop-workspaces` tag. Use Super+Page Up/Down on SinLessDesktop
to switch and add Shift to move the focused window.
