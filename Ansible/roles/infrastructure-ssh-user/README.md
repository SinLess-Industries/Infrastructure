This localhost role creates SinLess777's dedicated Ed25519 infrastructure login key. It stores the generated passphrase in the workstation's private SOPS configuration, outside Git. It does not sign the public key, authorize logins, or modify servers.

Preview: `task ansible:setup-infrastructure-ssh-user -- --check`

Create: `task ansible:setup-infrastructure-ssh-user -- -e '{"ssh_infrastructure_user_key_apply":true}'`

Desktop login: enable `ssh_infrastructure_user_key_enable_login_unlock` to install the XDG startup entry and load the existing key into Zsh’s agent. Loading lasts eight hours. Run `unlock-infrastructure-ssh-key` to refresh it without typing the passphrase. This does not unlock a CA key or authorize remote access.
