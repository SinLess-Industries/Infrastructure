# Ansible template review

The templates in `ansible/templates/` are rebuild material, not deployment-ready. Do not assume a template can render just because it exists.

| Family | Status before wiring a role |
| --- | --- |
| Chrony | Rendered with the stratum 1 list and a test LAN allow-list. Validate with Chrony on a disposable guest before deployment. |
| SSH | The server template passed a standalone `sshd -t` test before the banner was restored. Test the final drop-in with the distro config and fallback access. The client template puts the wildcard block before host-specific entries, so some overrides lose. Pass the host CA explicitly to known-hosts templates. |
| Zsh | The main shell and environment templates parsed with Starship on and off. `aliases.zsh.j2` and `prompt.zsh.j2` still fail Jinja parsing; fix both before enabling the shell role. |
| Proxmox | Hardware summary is reference material. A future networking role must resolve per-node interfaces and render a candidate only, then validate it before any approved reload. Do not apply the generated file directly. |
| Wazuh | Manager XML rendered locally, but has not passed the native validator. Fix the internal-options boolean rendering and remove the fallback cluster key before any rollout. Do not enable remote enrollment or active response by default. |
| Kubernetes | The remaining templates use legacy RKE2 inputs. Do not wire them in; Terraform owns Talos. |
| HAProxy and environment exports | Legacy health checks and routes include TLS verification bypasses. The environment export template writes credentials into a rendered file. Keep these out of live runs; use verified TLS and command-scoped secrets instead. |

First fix SSH and Zsh, then add repeatable local render checks with dummy values. Test changes on disposable hosts before any live use. Never use production credentials in a render fixture.
