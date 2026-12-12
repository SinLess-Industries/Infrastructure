# Shared Zsh and Starship

This playbook targets Debian-family Linux on x86-64 and ARM64. The homelab
inventory covers the seven Debian VMs and four Proxmox nodes. Talos is an
appliance OS with no general-purpose login shell. NixOS stays under Home
Manager. Windows, appliance containers, and stopped restore-test guests
are intentionally not targeted.

The Starship TOML in `ansible/templates/zsh/` is copied from the NixOS
desktop. It keeps the same prompt modules, colors, and symbols. The shell
also uses the desktop's Emacs bindings, history behavior, completion,
autosuggestions, and syntax highlighting. Nano is the default; Nix paths,
desktop hooks, and the legacy native prompt are not copied. Use FiraCode
Nerd Font in the terminal that displays the prompt.

Run from `ansible/` with verified host keys and an authorized administrator
connection. For VM accounts, the default managed user is `debian`; for
Proxmox it is `root`. Adjust the inventory for different existing accounts.

```sh
ansible-playbook -i inventory/homelab/shared-shell.yaml playbooks/shared-shell.yaml --limit prometheus-02 --check
ansible-playbook -i inventory/homelab/shared-shell.yaml playbooks/shared-shell.yaml --limit prometheus-02
```

The homelab inventory opts in to setting Zsh as the login shell for the
managed accounts, including Proxmox root. The generic role defaults still
require explicit opt-in for login changes. Add
`-e shared_shell_change_login=false` to install or refresh the setup without
changing the login shell. Use the appropriate admin connection and
`--limit shell_debian_vms` or `--limit shell_proxmox` for serial batches.
No service accounts, credentials, or services are changed by this role.

Existing regular `.zshrc` files are backed up and get a marked source block.
To roll back, remove that block or restore the backup, then restore the
original login shell if changed (for example, `usermod -s /bin/bash root`
from a working privileged session). No binary is downloaded through a pipe to
a shell: the role pins and verifies published Starship release SHA-256s.
