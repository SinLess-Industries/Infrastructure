#!/bin/sh
set -eu
s=$1
umask 077
install -d -m 0750 -o root -g nogroup /etc/k8s-api-monitor
install -d /usr/local/libexec
install -m 0640 -o root -g nogroup "$s/ca.crt" "$s/probe.pem" /etc/k8s-api-monitor/
install -m 0644 "$s/probe.py" /usr/local/libexec/k8s-api-monitor.py
install -m 0644 "$s/k8s-api-monitor.service" /etc/systemd/system/
systemctl daemon-reload
systemctl enable k8s-api-monitor
systemctl restart k8s-api-monitor
python3 - "$s" <<'PY'
from pathlib import Path
import os,sys,tempfile,subprocess,yaml
p=Path('/etc/prometheus/prometheus.yml')
original=p.read_text()
data=yaml.safe_load(original)
job='kubernetes-api-ha'
if not any(x['job_name']==job for x in data['scrape_configs']):
    data['scrape_configs'].insert(0, {'job_name':job,'scrape_interval':'30s','scrape_timeout':'8s','static_configs':[{'targets':['127.0.0.1:19643'],'labels':{'instance':'k8s-prod-api'}}]})
    candidate=yaml.safe_dump(data,sort_keys=False)
    assert yaml.safe_load(candidate)==data
    fd,name=tempfile.mkstemp(dir=p.parent)
    try:
        with os.fdopen(fd,'w') as f: f.write(candidate)
        st=p.stat()
        os.chown(name,st.st_uid,st.st_gid)
        os.chmod(name,st.st_mode & 0o777)
        promtool=next(str(q) for q in [Path('/usr/local/bin/promtool'),Path('/usr/bin/promtool')] if q.is_file())
        subprocess.run([promtool,'check','config',name],check=True,stdout=subprocess.DEVNULL)
        backup=p.with_name('prometheus.yml.before-k8s-api')
        subprocess.run(['cp','-an',str(p),str(backup)],check=True)
        os.replace(name,p)
        try:
            subprocess.run(['systemctl','reload','prometheus'],check=True)
        except subprocess.CalledProcessError:
            subprocess.run(['cp','-a',str(backup),str(p)],check=True)
            subprocess.run(['systemctl','reload','prometheus'],check=False)
            raise
    finally:
        Path(name).unlink(missing_ok=True)
PY
curl -fsS --retry 4 --retry-connrefused http://127.0.0.1:19643/metrics
