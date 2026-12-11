# Disposable PostgreSQL pilot

This is a single database replica (not HA), backed by Longhorn's replicated
`longhorn-pilot` storage. Use synthetic rows only. No external service or
gateway is created; ingress is limited to this dedicated namespace and the
KubeBlocks operator namespace. Do not put unrelated workloads in either
namespace. KubeBlocks generates the credentials in cluster; don't log or commit
them. This engine patch is pinned for the pilot, not a production upgrade plan.

Before enabling the pilot, check the operator and add-on HelmReleases are
Ready and the `postgresql` ClusterDefinition is Available. Render this app with
`kubectl kustomize kubernetes/namespaces/databases/postgresql-pilot`. After reconcile,
check the Cluster status, PVC binding, and that Longhorn places replicas on
both storage hosts. From a client pod in the same namespace, insert a test row,
make a PostgreSQL-native logical dump, restore it to a clean database, and
verify the row. Do not count a Velero filesystem copy of an active PostgreSQL
data directory as a database-native backup. Validate an independently stored
logical dump before storing real data or connecting NetBox.

`DoNotTerminate` deliberately prevents accidental deletion. Before deliberate
cleanup, review retained volumes and backups and change the termination policy
only with specific approval.
