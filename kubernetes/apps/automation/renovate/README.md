# Renovate pilot

Runs the upstream Renovate CLI against **SinLess-Industries/Infrastructure** only. There is no dashboard, Homepage card, Service, HTTP route, Kubernetes RBAC, or automated merge. The CronJob is suspended; its configuration and command line both enforce a full dry run. Repository-local Renovate preferences are ignored for this pilot so that the administrator configuration remains the source of truth. Flux and Kubernetes managers scan the Kubernetes tree and group updates into Helm chart and container image batches, with major updates separated.

## Credential and first run

- Use a dedicated, expiring fine-grained GitHub credential limited to this repository. For the dry run, start with read-only contents and pull-request permissions, plus GitHub's mandatory metadata read permission. Never reuse the GHCR pull token, grant GitHub writes for this check, or paste a token into chat.
- Provide Secret `renovate-github-auth`, key `token`, in namespace `automation`. Keep its source SOPS-encrypted with the repo's age/GPG recipients, outside the public OCI bundle, or use an approved private secret store. Nothing here creates that Secret or publishes a token.
- After Flux creates the suspended CronJob and the credential is provisioned, run one job manually without enabling the schedule:

  ```sh
  job="renovate-dry-run-$(date +%s)"
  kubectl --context admin@k8s-prod -n automation create job --from=cronjob/renovate "$job"
  kubectl --context admin@k8s-prod -n automation logs -f "job/$job"
  kubectl --context admin@k8s-prod -n automation wait --for=condition=complete "job/$job" --timeout=15m
  ```

Confirm that both chart and image dependencies are recognized and that no branches or PRs were created. Any move to a write-enabled credential or actual PR creation must be done separately, keeping auto-merge off.

References: [Renovate self-hosting](https://docs.renovatebot.com/self-hosted-configuration/), [Flux manager](https://docs.renovatebot.com/modules/manager/flux/), [GitHub permissions](https://docs.renovatebot.com/modules/platform/github/).
