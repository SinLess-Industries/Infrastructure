# AppArmor

The Ubuntu workstation playbook uses this role to verify kernel support, ensure
AppArmor and its utilities are installed, and keep the service enabled and
running. It does not modify the bootloader, write policy profiles, or change
existing profiles' enforcement modes.

The role also records the workstation's two existing Ubuntu protections in
`/etc/sysctl.d/90-workstation-apparmor.conf`: restricted unprivileged user
namespaces and restrictions on profile switching by unprivileged, unconfined
processes. It checks
kernel support before writing the configuration and applies only the named
settings, not the system's other sysctls.

Set `apparmor_manage_workstation_restrictions: false` to stop managing these
settings on a host with a separate policy. This does not remove a drop-in
already installed or disable the protections.

- `apparmor_manage`: Set to `false` when managing AppArmor separately.
- `apparmor_install_utils`: Set to `false` to skip the optional utilities.

Preview only AppArmor: `task ansible:preview-workstation -- --tags apparmor`.
Add `-K` if your local Ansible run needs a privilege prompt.
