# Semaphore private pilot

This is an isolated Semaphore UI, not a migration or a Talos recovery dependency. The single replica uses SQLite on its own retained 2 GiB Longhorn PVC. It has no public route, runner, Kubernetes token, SSH credentials, or production inventory. The namespace denies incoming and outgoing pod traffic; local Kubernetes port-forward remains available to authorized users. The image is pinned to the published archive for [Semaphore v2.20.23](https://github.com/semaphoreui/semaphore/releases/tag/v2.20.23).

Before enabling reconciliation, provision an age/GPG SOPS-encrypted Secret called **semaphore-pilot-auth** in the semaphore namespace with:

- **admin-password**: fresh, unique password for the initial pilot-admin account.
- **access-key-encryption**: freshly generated base64 for exactly 32 random bytes, for example with openssl rand -base64 32. Preserve this key alongside the backup. Do not rotate it independently of the stored access keys.

Use an encrypted file with the existing repository SOPS rule for Kubernetes Secret data. Do not put plaintext values in Git, chat, terminal arguments, or Flux substitutions. The encrypted pilot credentials are in semaphore-pilot-auth.sops.yaml, next to this README. The file is excluded from Kustomize and the public GHCR bundle. If the Secret is missing, the Pod cannot start. The generated Semaphore configuration and database share the PVC; treat this volume and its backups as sensitive. Changing the initial password Secret does not reset an existing account.

The Homepage card comes from an annotated HTTPRoute with no Gateway parent
or backend. It does not publish the UI or set up forwarding. Open the pilot
only through a localhost forward:

    kubectl --context admin@k8s-prod -n semaphore port-forward svc/semaphore 13005:3000

Visit http://127.0.0.1:13005, check that api/ping responds, then sign in as pilot-admin. Do not give the pilot production inventory, LAN egress, or SSH privileges. A first smoke run can target only localhost and print a fixed message. Before enabling any remote inventory, validate a read-only Proxmox health check separately, scope its credentials and network access, and verify a backup and restore. Take a consistent SQLite backup, or quiesce the process before filesystem-level copying. Keep Talos recovery runnable independently from the desktop.
