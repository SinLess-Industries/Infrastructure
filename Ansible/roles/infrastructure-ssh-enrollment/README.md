# Infrastructure SSH enrollment

Only the three verified Proxmox nodes are listed. Project Cal is not a target, and the DNS VMs must first be enrolled through a trusted console or guest administration channel.

The inventory requires an already authorized root transport or an approved local root execution context. Read-only inspection is default. Applying enrollment does not grant sudo unless explicitly selected, and leaves existing SSH keys and root logins unchanged. Administrator mode requires a securely provided password hash and verifies that the named account can only authenticate to SSH by public key before enabling the password. Never pass a password or hash on a command line or put it in Git.

The included host certificates and the user CA file are public. Private keys and sudo passwords do not belong here. Check certificate expiration before use; only host keys already verified by the current pins were signed.
