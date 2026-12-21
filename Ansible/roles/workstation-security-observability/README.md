# Workstation security observability

The role is included in the desktop playbook. Use the `dependency-scanning`
and `security-logging` tags to preview or apply just these controls.

## Dependency vulnerabilities

```sh
workstation-dependency-scan --refresh-db package-lock.json
workstation-dependency-scan package-lock.json
workstation-dependency-scan --refresh-db Cargo.lock
workstation-dependency-scan --refresh-db requirements.txt
```

Use a lockfile or a pinned requirements file. The wrapper uses a checksum-pinned
OSV-Scanner in offline scan mode and never fixes, installs or upgrades projects.
The explicit database refresh downloads a public ecosystem database; it does
not submit package coordinates. Refresh periodically; offline results cannot
cover vulnerabilities published after the cached database was downloaded.
An uncached ecosystem needs a first refresh. No CI or scheduled scans are added
by this role.

## Security events

```sh
workstation-auth-log "24 hours ago"
sudo ausearch -k workstation_identity -ts today -i
sudo ausearch -k workstation_privilege -ts today -i
sudo ausearch -k workstation_services -ts today -i
```

Authentication events remain in the local systemd journal. The Audit rule file
adds write and attribute-change records for local accounts, PAM and sudo policy,
and local systemd configuration. It does not capture file contents, keystrokes,
home-directory traffic or all executed programs. Standard audit records may
include process identities, arguments and affected paths, so avoid sharing raw
logs. The role does not change log readers, ship logs, or set immutable audit
policy. The desktop retains the Ubuntu journal and Audit rotation settings.
