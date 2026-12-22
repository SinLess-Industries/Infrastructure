# Grafana plugin credentials

The plugin install list is public configuration in `../release/plugin-config.yaml`.
This Secret contains optional integration credentials. Empty entries are not
configured credentials. The repository's Kubernetes SOPS rule
encrypts values under `stringData` using the existing age recipients.

From the Infrastructure repo root, edit the encrypted file with:

```sh
sops edit Kubernetes/apps/platform/monitoring/grafana/secrets/grafana-plugin-credentials.sops.yaml
```

Use read-only integration credentials whenever supported. For Google Analytics,
store the service-account JSON as a single string. The keys in this template are
for explicit mapping into each plugin's provisioning fields; Grafana does not
configure integrations just because this Secret exists. Gauge needs no secret.
Grafana Assistant uses its own Grafana Cloud connection setup.

For GitHub, create a fine-grained token scoped to only the repositories this
Grafana instance monitors. Start with read-only Contents, Issues and Pull
requests. Save it directly in the SOPS editor as `GRAFANA_GITHUB_TOKEN`; do not
use the GitHub CLI login token or paste a credential in chat. The Grafana
GitHub data source uses `secureJsonData.accessToken`.

For Proxmox, the token ID and token secret are separate encrypted keys:
`GRAFANA_PROXMOX_API_TOKEN_ID` and `GRAFANA_PROXMOX_API_TOKEN_SECRET`.
Adding them here does not install or provision the Proxmox VE Grafana plugin.

Before applying populated credentials, use the authorized Kubernetes SOPS
decryption path and wire only the keys used by the enabled integrations. Do not
apply encrypted YAML directly with kubectl, or replace an existing live Secret
with unconfigured entries. This Kustomize directory is intentionally not included
in the live release yet.

### Google Analytics 4

Use a dedicated Google Cloud service account with no project-wide IAM roles.
Enable the Google Analytics Data API and Admin API in its project. Grant the
service account Viewer access only on the intended GA4 property, not the entire
Analytics account. This plugin uses a service-account JSON key, not a
measurement ID or an API key.

To store an existing key from a local file without printing it or passing it as
a command-line argument, run this from the Infrastructure repo root:

```sh
jq -ce 'if .type == "service_account" and (.client_email | type == "string") and (.private_key | type == "string") then tojson else error("Expected a service-account JSON key") end' /path/to/service-account.json |
  sops set --value-stdin Kubernetes/apps/platform/monitoring/grafana/secrets/grafana-plugin-credentials.sops.yaml '["stringData"]["GRAFANA_GOOGLE_ANALYTICS_SERVICE_ACCOUNT_JSON"]'
```

Keep the plaintext key out of the repo and chat. After storing it securely,
remove the temporary download. Verify with a report for the intended numeric
GA4 property ID; a successful login alone does not prove property access.

### Grafana database encryption key

`grafana-encryption-key.sops.yaml` supplies `GF_SECURITY_SECRET_KEY` by
Secret reference. This is not a plugin token. Keep the encrypted key paired
with the database backup from its rotation epoch. Do not replace it in place
on an existing database: legacy Grafana data keys must first be rewrapped
and checked on an isolated restore.
