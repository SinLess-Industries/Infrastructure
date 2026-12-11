import json,os,pathlib,subprocess,sys,time,urllib.request,urllib.error
from contextlib import suppress
d=pathlib.Path(sys.argv[1]).resolve()
exe=sys.argv[2]
assert [line.split(':')[0].strip() for line in pathlib.Path('/proc/net/dev').read_text().splitlines()[2:]]==['lo']
assert len(pathlib.Path('/proc/net/route').read_text().splitlines())==1
cfg=d/'consul.json'
cfg.write_text(json.dumps({'datacenter':'homelab','node_name':'restore-drill','server':True,'bootstrap_expect':1,'data_dir':str(d/'data'),'bind_addr':'127.0.0.1','client_addr':'127.0.0.1','acl':{'enabled':True,'default_policy':'deny','enable_token_persistence':False}}))
opener=urllib.request.build_opener(urllib.request.ProxyHandler({}))
def req(path,method='GET',data=None,token=None,timeout=10):
    headers={'X-Consul-Token':token} if token else {}
    r=urllib.request.Request('http://127.0.0.1:8500/v1/'+path,method=method,data=data,headers=headers)
    with opener.open(r,timeout=timeout) as r: return r.read()
def ready():
    for _ in range(40):
        try:
            if json.loads(req('status/leader',timeout=2)): return
        except (OSError,ValueError): pass
        time.sleep(1)
    raise RuntimeError('Isolated Consul did not elect a leader')
with (d/'log').open('w') as log:
    p=subprocess.Popen([exe,'agent','-config-file='+str(cfg)],stdout=log,stderr=log)
    try:
        ready()
        tmp=json.loads(req('acl/bootstrap','PUT',b''))['SecretID']
        req('snapshot','PUT',(d/'source.snap').read_bytes(),tmp,timeout=45)
        ready()
        recovery=json.loads((d/'recovery.json').read_text())['SecretID']
        catalog=json.loads(req('catalog/services',token=recovery))
        assert any('prometheus' in k.lower() for k in catalog), 'Restored Prometheus catalog entry missing'
        pols=json.loads(req('acl/policies',token=recovery))
        assert any(pol['Name']=='global-management' for pol in pols), 'Restored management ACL missing'
        print(f'PASS: restored Consul catalog ({len(catalog)} service names) and ACLs; original recovery credential works')
    finally:
        p.terminate()
        try: p.wait(timeout=10)
        except subprocess.TimeoutExpired: p.kill();p.wait()
