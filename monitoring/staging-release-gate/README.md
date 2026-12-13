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
