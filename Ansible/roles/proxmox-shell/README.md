# Proxmox | Root shell

This opt-in role uses the existing shared interactive Zsh template, aliases,
and the Starship appearance. It does not touch .zshenv or SSH settings.
The root profile only loads for interactive Zsh sessions. It strips
workstation integration hooks and extra completions, and uses only Git and
systemd plugins from a pinned Oh My Zsh checkout with auto-updates disabled.
It does not source root SSH-agent state or load personal credentials.

Install Zsh, Nano, Git and Starship from Proxmox's existing Debian repositories.
The role writes backed-up, root-only dotfiles. Existing Bash and noninteractive
automation are unchanged. Start `zsh -il` in a root terminal to use it without
changing login-shell defaults. Set `proxmox_shell_set_login_shell: true` only
if you explicitly want Zsh to be root's login interpreter.

Before changing the pinned Oh My Zsh commit, audit the source and rerun role
validation. No upstream installation script is piped into a root shell.
