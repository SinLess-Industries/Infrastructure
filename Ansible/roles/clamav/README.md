# Workstation ClamAV

Ansible installs Ubuntu's ClamAV command-line scanner and enables the
`clamav-freshclam` service for automatic signature updates. The on-access service watches only the desktop user's Downloads folder. It
does not schedule scans, move files, or delete files. The signature updater
stays active independently.

- `clam-scan ~/Downloads/suspicious.zip` scans one file and automatically
  quarantines it if flagged. It uses the same locked quarantine as
  `clam-quarantine`.
- `clam-scan --report-only ~/Downloads` scans a file or directory without
  moving anything. It does not traverse symlinks or nested filesystems.
- `clam-quarantine ~/Downloads/suspicious.zip` scans one regular file and
  moves it into a private directory under `~/.clamav-quarantine` only when
  ClamAV detects something. The quarantine directory is owner-only, and the
  moved file is read-only and has no execute permissions. Keep the reported path to review the result.
  This is not secure deletion and scanners have size and format limits.

Run both as the desktop user. Exit status is 0 for no detection, 1 for a
detection, and 2 on an error, including a quarantine move that cannot be
verified. A clean result is not a guarantee that a file is safe.

Preview: `task ansible:preview-workstation -- --tags clamav`.
Apply just this role: `task ansible:configure-workstation -- --tags clamav`.
Set `clamav_manage: false` if ClamAV is managed separately.

The dedicated `workstation-clamav-on-access` systemd unit uses Ubuntu's
local-socket ClamAV daemon. It does not use the packaged on-access
unit's automatic move action. The watcher logs to
`/var/log/workstation-clamav/on-access.log`. Configure
`clamav_on_access_prevention: false` and apply for alert-only mode. The
watcher does not monitor Projects, the home directory generally, or
Recovery, and does not block access when a scan could not run.
