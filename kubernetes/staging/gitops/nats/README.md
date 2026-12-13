# Staging NATS storage recovery

The three pre-bound local volumes are synthetic test fixtures on
`talos-staging-01`. After a Talos upgrade, missing directory mount events
can prevent NATS from starting even though the claims remain Bound.

Before recovering a directory, check any staged backup for data and restore
it if present. Do not delete or rebind the PVs or PVCs. The fixture prep Pod
mounts only the three intended directories, creates missing ones, and fixes
their ownership to 1000:1000 and mode to 0750; it does not delete their contents.

```sh
export KUBECONFIG="$HOME/.kube/k8s-staging"
test "$(kubectl config current-context)" = admin@k8s-staging
kubectl apply -f kubernetes/staging/gitops/nats/prepare-local-fixtures.yaml
kubectl -n staging-canary wait --for=jsonpath='{.status.phase}'=Succeeded pod/prepare-staging-nats-fixtures --timeout=60s
kubectl -n staging-canary delete pod prepare-staging-nats-fixtures
kubectl -n staging-nats rollout status sts/nats --timeout=3m
```

Run `scripts/check-nats-candidate.sh <staged-git-revision>` to verify
authentication, message persistence, leader failover, and recovery. This
configuration must not be run against production.
