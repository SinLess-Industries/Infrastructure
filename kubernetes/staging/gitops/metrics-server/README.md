# Metrics Server staging check
Install chart 3.14.0 from https://kubernetes-sigs.github.io/metrics-server/
with values.yaml into staging kube-system, after enabling kubelet serving
certificate bootstrap in staging Terraform. Validate the four node identities
with scripts/approve-staging-metrics-csrs.py before signing their pending
serving requests. Revisit pending requests on certificate rotation.
Apply workload.yaml in staging, then run scripts/check-staging-metrics-server.sh.
The test requires validated APIService TLS and fresh CPU and memory data for
every ready node and the probe pod. It also verifies kubectl top output.
It does not change production or enable promotion. Remove only the
metrics-server-check namespace after the test; keep the staging service.
