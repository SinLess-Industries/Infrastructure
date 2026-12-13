# Private Docs staging release gate
The staging check takes an exact 64-character source commit, verifies the
OCI source and Kustomization revisions, and checks three HTTP responses.
Do not publish production merely because the staging smoke ConfigMap is Ready.
An unattended promotion runner with narrow destination permissions must
handle the gate result and enable promotion only for the tested artifact.
The old broad production publisher stays disabled.

The check-and-report wrapper publishes the latest decision via VM 257's
loopback app exporter; Grafana routes rejected candidates to Discord Homelab.
Install report.py as report-release.py with the paths in the wrapper; retain
the release metric block when replacing the existing app exporter. A
synthetic all-zero revision tests failure without deploying a broken app.

The old shared decision metric is retired; the independent desktop runners
report pass/fail per app through report-independent.sh. Install the Python
reporter in /usr/local/lib/k8s-app-health on VM 257 alongside the exporter.
Alerts use stable app labels; revision and decision time are separate
metrics. A pass overwrites that app's previous rejection. Reporting is
best-effort and cannot permit or block publishing. To test failure/recovery
without notifying Discord, call report() with a temporary directory
outside the exporter path and check fail then pass overwrite only that app.
