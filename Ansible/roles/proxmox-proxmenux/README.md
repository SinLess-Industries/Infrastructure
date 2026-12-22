# Proxmox | ProxMenux CLI only

The public upstream bootstrap installs the web monitor and can fetch additional code. This role deliberately never downloads or executes it, exposes a web UI, installs a service, or executes any menu script at apply time. It also never replaces an existing unrelated `menu` or `proxmenux` command. The role defaults off and cannot proceed with no approved artifact.

## Approve and prepare the artifact

Review an immutable upstream source commit and every CLI helper to be distributed. Build a relocatable CLI-only tar.gz on a trusted workstation, with no monitor, dashboard, service units, installers, in-menu updater, or network fetch/dispatch of unreviewed privileged scripts. Review and adapt the entrypoint to locate its support files relative to its resolved release location, not the upstream global bootstrap path. The archive layout is:

- `bin/proxmenux-menu`: executable reviewed entrypoint.
- `share/...`: only the reviewed runtime assets and local helpers.

The role accepts only this layout and regular files/directories; it refuses links, path traversal, duplicates, oversized archives, or a bad digest. It validates the archive before host changes and verifies it again before atomic extraction. Structural checks do not replace code review.

Set `proxmox_proxmenux_cli_enabled: true`, `proxmox_proxmenux_version`, the reviewed `proxmox_proxmenux_source_commit` (full commit SHA), `proxmox_proxmenux_cli_artifact` (absolute path on the controller), and the approved `proxmox_proxmenux_cli_sha256`. Record the commit and archive hash together in your review record. Do not set the opt-in until the artifact has been reviewed. `--check` verifies local artifact contents and reports the plan without changing hosts.

Install/upgrade places the version under `/opt/proxmox-proxmenux/releases` and activates `/usr/local/bin/proxmenux`. Users may run it interactively only after rollout approval. Any operation subsequently selected in the menu is intentionally outside the Ansible role.
