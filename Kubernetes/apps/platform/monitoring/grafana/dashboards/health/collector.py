import json,os,ssl,time,urllib.request,concurrent.futures
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
nodes={'pve-01':'10.42.0.63','pve-03':'10.42.0.65','pve-04':'10.42.0.49'}
cps={'cluster':'10.43.0.1'}
sa=Path('/var/run/secrets/kubernetes.io/serviceaccount')
def get(url,h,ctx=None):
 with urllib.request.urlopen(urllib.request.Request(url,headers=h),timeout=3,context=ctx) as f:return f.read()
def observe(label,ip,kind):
 if kind=='etcd':
  h={'Authorization':'Bearer '+(sa/'token').read_text().strip()}
  ctx=ssl.create_default_context(cafile=str(sa/'ca.crt'))
  try:
   get('https://'+ip+':443/readyz/etcd',h,ctx)
   return [f'proxmox_home_etcd_ready{{instance="{label}"}} 1']
  except urllib.error.HTTPError as e:
   if e.code==500:return [f'proxmox_home_etcd_ready{{instance="{label}"}} 0']
  except Exception:pass
  return []
 h={'Authorization':'PVEAPIToken='+os.environ['PVE_USER']+'!'+os.environ['PVE_TOKEN_NAME']+'='+os.environ['PVE_TOKEN_VALUE']}
 try:
  d=json.loads(get('https://'+label+'.local.sinlessindustries.com:8006/api2/json/nodes/'+label+'/status',h))['data']
  val=float(d['wait'])
  if 0<=val<=1:return [f'proxmox_home_host_iowait_ratio{{host="{label}"}} {val}']
 except Exception:pass
 return []
class Handler(BaseHTTPRequestHandler):
 def do_GET(self):
  if self.path not in ('/metrics','/healthz'): self.send_error(404);return
  rows=[]
  if self.path=='/metrics':
   with concurrent.futures.ThreadPoolExecutor(max_workers=6) as p:
    for val in p.map(lambda x:observe(*x),[(k,v,'pve') for k,v in nodes.items()]+[(k,v,'etcd') for k,v in cps.items()]):rows.extend(val)
   try:
    info=json.loads(Path('/var/run/backup-status/status.json').read_text())
    for name in ('r2_etcd','pbs'):
     if float(info.get(name,0))>0:rows.append(f'proxmox_home_backup_verified_timestamp_seconds{{backup="{name}"}} {float(info[name])}')
    if float(info.get('r2_checked',0))>0:rows.append(f'proxmox_home_backup_observed_timestamp_seconds{{backup="r2_etcd"}} {float(info["r2_checked"])}')
   except (OSError,ValueError,TypeError):pass
  out=('\n'.join(rows)+'\n').encode();self.send_response(200);self.send_header('Content-Type','text/plain; version=0.0.4');self.end_headers();self.wfile.write(out)
 def log_message(self,*args):pass
ThreadingHTTPServer(('0.0.0.0',9107),Handler).serve_forever()
