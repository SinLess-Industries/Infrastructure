# Terraform retirement

The old generated Kubernetes production stack and the running code for its
Proxmox VM module were removed. The Terraform Taskfile no longer exposes
the old plan, apply, destroy, or state-changing commands. The legacy
Ansible Kubernetes deploy phase stops before generating or applying Terraform.

- `variables.tf` and `main.auto.tfvars` are unchanged.
- `legacy-inputs/proxmox-vm-cluster.variables.tf.txt` preserves the old
  module input definitions verbatim; the module's computed locals are adjacent.
- `legacy-inputs/kubernetes-production.tfvars.example` records both sets of
  production module inputs. It is a reference, not an executable stack.
- Kubernetes Ansible group variables were left unchanged.

Do not apply resources until a replacement configuration has been reviewed.

## Providers

The root configuration declares and locks the four providers below. It has no
resource or module declarations. This provider-only setup does not reactivate
the retired Kubernetes deployment or migrate any existing state.

| Provider | Source | Pin | Authentication |
| --- | --- | --- | --- |
| Cloudflare | `cloudflare/cloudflare` | `5.30.0` | A scoped `CLOUDFLARE_API_TOKEN` in the environment |
| Proxmox | `Telmate/proxmox` | `3.0.2-rc10` | Existing `proxmox_api_*` input variables, supplied externally; use a new scoped token when needed |
| AWS | `hashicorp/aws` | `6.75.0` | Standard AWS credential chain, such as an SSO-backed `AWS_PROFILE`; select the region with `AWS_REGION` |
| Google Cloud | `hashicorp/google` | `8.12.0` | Application Default Credentials; select the project with `GOOGLE_PROJECT` |

The Telmate 3.x pin is a release candidate. Google 8 is a major-version change; there were no active resource declarations to migrate.

Do not write API tokens, AWS credentials, or Google service account keys into
tracked files. For a credential-free check, copy the provider definitions,
variable declarations, and lockfile into a temporary directory, run
`terraform init -backend=false -lockfile=readonly` there, then
`terraform validate`. Do not use the retired stack's state for the check.

## Provider credentials and R2 state

Edit the encrypted file on the authorized workstation:

    sops edit Terraform/tfvars.sops.yaml
    ./Terraform/run-with-sops.py --status

The status command never prints credential values. Provider credentials are
injected only into the launched Terraform process. The AWS provider can use
`AWS_PROFILE` or its own AWS access keys; Google can use ADC or encrypted
service account JSON. Proxmox write credentials must not be used against the
retired local API endpoint or with TLS verification disabled. The legacy
endpoint and TLS setting are still present in `main.auto.tfvars` and must be
reviewed before connecting Proxmox.

The private R2 backend uses `sinless-industries/terraform-state/infrastructure/terraform.tfstate`.
Other Terraform workspaces also remain below `terraform-state/`. Terraform
1.10 or later is required for S3 lockfiles. Populate `R2_STATE_ACCESS_KEY_ID`
and `R2_STATE_SECRET_ACCESS_KEY`, plus `R2_STATE_SESSION_TOKEN` for temporary
credentials. These are separate from both AWS provider and backup credentials.
On Linux the wrapper supplies the R2 profile in an anonymous memory-only file.
Use credentials scoped to the state prefix where available; a persistent
bucket-level writer could also affect backups and needs explicit approval.

After approved R2 credentials are in place, initialize without migrating old
state:

    ./Terraform/run-with-sops.py init -reconfigure

No state was uploaded or migrated during setup.

The SOPS file contains only the delegated R2 credential scoped to
`terraform-state/`. The parent secret is not stored in this repository.
The current folder credential expires 2026-12-27T06:55:28.000Z; the dedicated
bucket parent token expires 2027-03-20T06:55:28Z. Reissue the delegated
credential before expiration rather than falling back to the backup credentials.

## Reusable modules

- [Proxmox VM](modules/proxmox-vm/README.md): template-based VMs with an independent Cloud-Init drive, configurable compute, networking, and one or more storage disks. No root stack instantiates it yet.
