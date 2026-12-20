# Production rebuild handoff

The retired service definitions and old GitHub workflows are removed locally. This is not a runnable production application bootstrap yet. No live resources or state were changed.

- Keep Terraform/Ansible for production Proxmox VM provisioning and RKE2. Provide the stable RKE2 server token through the operator environment before the cluster can exist; never commit it. Set up trusted Proxmox TLS and choose a backed-up locking state backend before applying.
- Flux bootstrap is defined in `Kubernetes/bootstrap/`, with a bootstrap-only entry point in `Kubernetes/cluster/`. Install compatible controllers and define the app reconciliation graph before enabling workloads. Use SOPS-encrypted Kubernetes secrets, age for automated decryption, and an offline PGP recovery key. Bootstrap the age private key out of band and keep a recovery copy outside the cluster.
- Build new GitHub workflows; retain the Kubernetes runners and Renovate configuration. Replace the removed smoke scripts with new rollout and restore checks.
- Aerealith AI does not deploy Redis. KubeBlocks is staged in `data-services` for future shared data services; install its matching release CRDs before unsuspending the operator. NATS is in `platform/data-services/nats/` and runs in `data-services`. Keep Garage under `platform/data-services/garage/` for local S3, and configure Velero to use Cloudflare R2 for offsite backups. The old Garage endpoint is removed and the default backup location is disabled until the R2 endpoint and credentials are supplied. TrueNAS on PVE-04 is a later VM build; preserve UniFi and Proxmox Backup Server. No VM cleanup is authorized by this repo-only change.
- Preserve cert-manager, Istio and Cilium. Use Flagger for selected canaries; keep rolling deployments by default. Reconnect self-hosted observability and alert routing, and start Kyverno in audit mode.

### Application layout

Production configuration is grouped by dependency in [the app tree](../../Kubernetes/apps/README.md): foundation, shared platform services, and workloads. Namespace names and workload identities are unchanged. Historical ADRs and the previous-source column below intentionally preserve their original paths.

## SOPS cutover inventory

Use the same Secret names and key shapes where kept workloads already consume them. This table contains names only, not credential values. Old source manifests are available in Git history. Review cross-namespace consumers before enabling sync.

| Namespace | Secret | Keys | Previous source |
| --- | --- | --- | --- |
| gitops | `controller-manager` | github_app_id, github_app_installation_id, github_app_private_key | `Kubernetes/apps/prod/gitops/config/externalsecret-actions-runner-controller.yaml` |
| kube-system | `longhorn-backup-credentials` | AWS_ACCESS_KEY_ID, AWS_ENDPOINTS, AWS_REGION, AWS_SECRET_ACCESS_KEY | `Kubernetes/apps/prod/kube-system/config/externalsecret-longhorn.yaml` |
| monitoring | `grafana-admin` | admin-user, discordAlertWebhookUrl, discord_alert_webhook_url, grafanaAdminPassword, grafana_admin_password, postgresGrafanaPassword, postgres_grafana_password | `Kubernetes/apps/prod/monitoring/config/externalsecret-grafana-admin.yaml` |
| monitoring | `loki-s3-credentials` | S3_ACCESS_KEY_ID, S3_ENDPOINT, S3_FORCE_PATH_STYLE, S3_INSECURE, S3_REGION, S3_SECRET_ACCESS_KEY | `Kubernetes/apps/prod/monitoring/config/externalsecret-loki-s3.yaml` |
| monitoring | `mimir-s3-credentials` | S3_ACCESS_KEY_ID, S3_ENDPOINT, S3_FORCE_PATH_STYLE, S3_INSECURE, S3_REGION, S3_SECRET_ACCESS_KEY | `Kubernetes/apps/prod/monitoring/config/externalsecret-mimir-s3.yaml` |
| monitoring | `observability-object-storage` | S3_ENDPOINT, S3_FORCE_PATH_STYLE, S3_INSECURE, S3_REGION | `Kubernetes/apps/prod/monitoring/config/externalsecret-observability.yaml` |
| monitoring | `pyroscope-s3-credentials` | S3_ACCESS_KEY_ID, S3_ENDPOINT, S3_FORCE_PATH_STYLE, S3_INSECURE, S3_REGION, S3_SECRET_ACCESS_KEY | `Kubernetes/apps/prod/monitoring/config/externalsecret-pyroscope-s3.yaml` |
| monitoring | `tempo-s3-credentials` | S3_ACCESS_KEY_ID, S3_ENDPOINT, S3_FORCE_PATH_STYLE, S3_INSECURE, S3_REGION, S3_SECRET_ACCESS_KEY | `Kubernetes/apps/prod/monitoring/config/externalsecret-tempo-s3.yaml` |
| networking | `cloudflared-sinlessgames` | tunnel_id, tunnel_token, zone_id | `Kubernetes/apps/prod/networking/cloudflared/externalsecret-cloudflared-tunnels.yaml` |
| networking | `cloudflared-helix` | tunnel_id, tunnel_token, zone_id | `Kubernetes/apps/prod/networking/cloudflared/externalsecret-cloudflared-tunnels.yaml` |
| networking | `platform-integrations` | account_id, cloudflare_api_token, external_dns_api_token | `Kubernetes/apps/prod/networking/config/externalsecret-networking-integrations.yaml` |
| security | `platform-integrations` | account_id | `Kubernetes/apps/prod/security/external-secrets/externalsecret-platform-integrations.yaml` |
| security | `velero-s3-credentials` | awsAccessKeyId, awsSecretAccessKey, cloud, s3Url, s3_url | `Kubernetes/apps/prod/security/external-secrets/externalsecret-velero-s3.yaml` |
| data-services | `garage-bootstrap-secrets` | LOKI_BUCKET, LOKI_S3_ACCESS_KEY_ID, LOKI_S3_SECRET_ACCESS_KEY, LONGHORN_BACKUP_ACCESS_KEY, LONGHORN_BACKUP_BUCKET, LONGHORN_BACKUP_SECRET_KEY, MIMIR_BUCKET, MIMIR_S3_ACCESS_KEY_ID, MIMIR_S3_SECRET_ACCESS_KEY, PYROSCOPE_BUCKET, PYROSCOPE_S3_ACCESS_KEY_ID, PYROSCOPE_S3_SECRET_ACCESS_KEY, S3_ACCESS_KEY_ID, S3_SECRET_ACCESS_KEY, TEMPO_BUCKET, TEMPO_S3_ACCESS_KEY_ID, TEMPO_S3_SECRET_ACCESS_KEY, VELERO_ACCESS_KEY, VELERO_BUCKET, VELERO_SECRET_KEY | `Kubernetes/apps/prod/sinless-games/garage/externalsecret-garage-bootstrap.yaml` |
| data-services | `garage-secrets` | garage_admin_token, garage_admin_user, garage_metrics_token, garage_rpc_secret, garage_ui_auth_bcrypt, s3_access_key_id, s3_secret_access_key | `Kubernetes/apps/prod/sinless-games/garage/externalsecret-garage.yaml` |
| automation | `sinless-games-workload-secrets` | n8n_basic_auth_password, n8n_encryption_key | `Kubernetes/apps/prod/sinless-games/policies/externalsecret-sinless-games-workloads.yaml` |

The former SinLess Games shared mesh and policy overlays are retired. Garage and OpenCost keep their service-specific access and routes in their platform folders. The shared wildcard certificate remains in the SinLess Games config folder. Review namespace-wide network guardrails before enabling production reconciliation.

Aerealith AI requests TLS for `aerealith.com` and `*.aerealith.com`. Before reconciliation, give the cert-manager Cloudflare DNS-01 token access to the `aerealith.com` zone. The generated TLS Secret is `wildcard-aerealith-com` in `aerealith-ai`; do not commit the generated private key.

Endless Codex requests TLS for `endless-codex.com` and `*.endless-codex.com` using the Cloudflare DNS-01 solver. Authorize the cert-manager DNS token for this zone before reconciliation. The issued TLS Secret will be `wildcard-endless-codex-com` in `endless-codex`.

SinLess Industries requests TLS for `sinlessindustries.com` and `*.sinlessindustries.com` using Cloudflare DNS-01. Grant the cert-manager DNS token access to this zone before reconciliation. Its TLS Secret is `wildcard-sinlessindustries-com` in `sinless-industries`.
