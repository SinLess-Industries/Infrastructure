# Consul leader failover staging fixture
Use only the admin@k8s-staging context. Apply cluster.yaml in staging and
run scripts/check-staging-consul.sh from the repository root. This uses
three servers on separate nodes, a namespaced DNS client, and no production
Consul credentials or discovery changes. The script registers a test service,
replaces the leader, measures DNS failures, verifies a consistent catalog
read and KV write, and checks all three voters return. Its storage is
disposable and does not test recovery from persistent volumes. The Consul
API is for the test namespace only and must not be exposed outside it.
