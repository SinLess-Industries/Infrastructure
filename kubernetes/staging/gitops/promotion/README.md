The old production publisher stays disabled. The desktop gate checks the
staging OCI source, observed Flux revision, deployment and HTTP responses.
On success it signs the source commit. The hosted workflow verifies the
signature and only replaces the Private Docs workload in the known production
baseline. This covers the Git-managed workload, not out-of-band site content or
networking. The staging copy of the private content is not part of the bundle.
The staging failure path emits a Grafana signal for Discord Homelab.

Install the timer as the desktop user with access to the staging kubeconfig
and the GitHub Actions workflow. The worktree and private signing key must
stay available on the desktop; no promotion happens while it is offline.
Keep the signing key out of Git. Disable the timer to pause promotion.
