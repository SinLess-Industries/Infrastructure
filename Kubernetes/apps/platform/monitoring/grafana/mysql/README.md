# Grafana MySQL storage

This is a single KubeBlocks-managed MySQL server in monitoring with a dedicated TrueNAS NFSv4.2 PVC. It is not Grafana's active database. Do not enable it until the intended workers pass the cross-worker NFS test and the MySQL component/version is verified against the installed add-on. Keep the PVC retained and back up the database separately. An authenticated SQL check and data migration verification are required before changing Grafana. One database server is not database HA.
