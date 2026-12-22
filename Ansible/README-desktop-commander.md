# Desktop Commander updates on Proxmox

The playbook only accepts pve-01, pve-03 and pve-04. It does not alter Desktop Commander approval settings, registration, credentials, SSH policy or any guest. Root transport is required. Omit both apply flags for a read-only preflight.

Apply on one node, then verify its agent reconnects before the next:
```sh
ANSIBLE_CONFIG=Ansible/ansible.cfg Ansible/.venv/bin/ansible-playbook -i Ansible/inventory/proxmox.yaml Ansible/playbooks/update-desktop-commander.yaml --limit pve-03 -e '{"desktop_commander_update_apply":true,"desktop_commander_update_now":true}'
```

The playbook enables hourly stable-release checks at separate UTC minutes. The updater stages the exact npm release and verifies SHA-512 lockfile integrity; lifecycle scripts are disabled during installation. It defers if the running service has child processes, restarts only Desktop Commander, and requires a connection-success message from the new systemd invocation. If that fails it restores the old service command and suppresses more automatic attempts for that exact release. No firmware, operating-system, Proxmox or VM updates are performed.
