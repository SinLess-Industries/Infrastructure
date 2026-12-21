# Desktop login sound

Plays Systems Online once per new GNOME desktop session using the existing
PipeWire default audio output. Does not play on unlock or in new terminal
shells and does not change output volume, mute, or notification settings.
Set `workstation_login_sound_enabled: false` to remove the autostart entry.

Run the standalone playbook from `Ansible/` as the desktop user:

    .venv/bin/ansible-playbook -i inventory/dev.yaml playbooks/configure-desktop-login-sound.yaml

Also included in the workstation playbook under the `desktop-login-sound` tag.
