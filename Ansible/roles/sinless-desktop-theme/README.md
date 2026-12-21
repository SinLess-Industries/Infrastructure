# Sinless desktop theme

Run as your normal user from an active Ubuntu GNOME desktop session:

    cd Ansible
    .venv/bin/ansible-playbook -i inventory/dev.yaml playbooks/configure-desktop-theme.yaml

Add `--check` to preview. The main workstation playbook also includes the
role under the `desktop-theme` tag. This role applies the approved image
in both appearance modes, prefers GNOME dark mode, uses GNOME's built-in
green accent, and installs a custom Gunmetal palette for the default
native Ptyxis profile when one exists. It leaves dock, fonts, icons,
shortcuts, and other profiles alone.
