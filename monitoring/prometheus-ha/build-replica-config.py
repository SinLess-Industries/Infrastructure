import sys
from pathlib import Path
src,dst,replica=sys.argv[1:]
s=Path(src).read_text()
anchor="    origin_prometheus: pve-prometheus-01\n"
assert s.count(anchor)==1 and "    __replica__:" not in s
s=s.replace(anchor,anchor+f"    cluster: homelab-offcluster-prometheus\n    __replica__: {replica}\n",1)
start=s.index("  - name: grafana-cloud\n")
cloud=s[start:]
assert cloud.count("\n  - name:")==0 and "write_relabel_configs:" not in cloud
s=s[:start]+cloud.replace("  - name: grafana-cloud\n","""  - name: grafana-cloud
    write_relabel_configs:
      - source_labels: [job]
        regex: prometheus
        action: drop
""",1)+"\n"+cloud.replace("  - name: grafana-cloud\n","""  - name: grafana-cloud-replica-health
    write_relabel_configs:
      - source_labels: [job]
        regex: prometheus
        action: keep
      - source_labels: [__name__]
        regex: up|prometheus_build_info
        action: keep
      - target_label: cluster
        replacement: homelab-prometheus-self-"""+replica+"""
      - target_label: prometheus_replica
        replacement: """+replica+"\n",1)
Path(dst).write_text(s)
