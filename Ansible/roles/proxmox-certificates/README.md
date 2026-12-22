# Proxmox | Certificates

This role manages Proxmox-native ACME DNS-01 with Cloudflare for the three
private pve-0[134].local.sinlessindustries.com management hostnames.
Cloudflare serves the public _acme-challenge TXT records; the hosts, UI and
API remain on the management network. This is not Cloudflare Origin CA.

Select the certificates phase explicitly. A normal invocation with default
variables, or any Ansible check-mode invocation, reads only node ACME settings
and certificate presence. It never decrypts the DNS credential, contacts the
CA, or changes the cluster.

## Apply inputs

- Set the explicit phase and proxmox_certificates_apply: true only in an
  approved window with healthy quorum and pve-01 included in the play.
  The cluster-wide account and plugin are written once via pve-01; node
  accounts and certificates use the individual host names. Do not use a
  free Ansible strategy for this cluster workflow.
- Staging is the default. To actually order/install a staging certificate,
  set proxmox_certificates_issue and proxmox_certificates_allow_staging_install
  to true. This temporarily gives the management UI an untrusted test
  certificate; use only after approving that impact. Start with pve-01.
  Production requires changing proxmox_certificates_environment to production,
  setting proxmox_certificates_allow_production: true, and explicitly
  approving replacement of the staging certificate on promotion.
- An account is registered only if absent, with
  proxmox_certificates_acme_contact and proxmox_certificates_accepted_tos_url.
  Obtain the current terms URL from the selected ACME directory and review it
  before giving approval. The two environments use separate named accounts.
- Provide proxmox_certificates_sops_file, an absolute controller-side path
  ending in .sops.yaml or .sops.yml. It must decrypt to a mapping containing
  cloudflare_dns_token and cloudflare_zone_id, using the controller's ordinary
  SOPS identity. Use a dedicated Cloudflare token scoped to the
  sinlessindustries.com zone with Zone DNS Edit and Zone Read as required.
  Do not reuse the backup key, a global API key, or a plaintext .env file.
  No tokens are created or revoked. Decryption and use are suppressed from
  Ansible logs; the DNS values reach Proxmox's private cluster store through
  stdin, not command-line arguments or a role-generated credential file.
- The dedicated plugin ID defaults to sinlessindustries-dns. If it already
  exists, the role verifies type and provider but neither overwrites its
  credential nor changes existing plugins. Rotate explicitly through Proxmox
  or choose a fresh plugin ID and an approved certificate migration.
- Existing custom certificates and differing prior ACME settings are
  protected unless proxmox_certificates_allow_replace_existing is explicitly
  set. Additional ACME domains and legacy domain lists are never changed.
  After a successful order, Proxmox renews automatically. Check the pve-daily-update
  timer and validate the chosen production hostname and certificate from a
  management-network client before using it as an API trust anchor.

References: [Proxmox certificate management](https://pve.proxmox.com/pve-docs/chapter-sysadmin.html#sysadmin_certs),
[Cloudflare API token permissions](https://developers.cloudflare.com/fundamentals/api/reference/permissions/).
