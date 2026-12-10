# Apps by namespace

Each app lives in `apps/<namespace>/<app>/` with its own `kustomization.yaml`. The namespace is declared once in `namespaces/<namespace>/`; don't duplicate it under individual apps.

To enable an app in production, add its Flux Kustomization under `clusters/k8s-prod/` and list it explicitly in that directory's `kustomization.yaml`. Point it to the app's directory and depend on the namespace Kustomization and any required controllers. Adding files here alone does not enroll the app.

For Flux-managed Secrets, use SOPS with the repo's age and GPG recipients, then enable Flux SOPS decryption on the corresponding app Kustomization. Provision the age identity separately in the cluster; never commit it. Neither the app catalog nor local admin kubeconfigs belong in the sync path.
