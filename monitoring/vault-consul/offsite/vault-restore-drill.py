import json,os,pathlib,subprocess,sys,time,urllib.request,urllib.error
d=pathlib.Path(sys.argv[1]).resolve()
exe=sys.argv[2]
assert [x.split(':')[0].strip() for x in pathlib.Path('/proc/net/dev').read_text().splitlines()[2:]]==['lo']
assert len(pathlib.Path('/proc/net/route').read_text().splitlines())==1
cfg=d/'vault.hcl'
cfg.write_text('disable_mlock = true\napi_addr = "http://127.0.0.1:18200"\ncluster_addr = "https://127.0.0.1:18201"\nstorage "raft" {\n path = "'+str(d/'data')+'"\n node_id = "isolated-drill"\n}\nlistener "tcp" {\n address = "127.0.0.1:18200"\n cluster_address = "127.0.0.1:18201"\n tls_disable = true\n}\n')
(d/'data').mkdir()
o=urllib.request.build_opener(urllib.request.ProxyHandler({}))
def api(path,data=None,token=None,raw=None):
    h={'Content-Type':'application/octet-stream' if raw is not None else 'application/json'}
    if token: h['X-Vault-Token']=token
    req=urllib.request.Request('http://127.0.0.1:18200/v1/'+path,data=raw if raw is not None else (None if data is None else json.dumps(data).encode()),headers=h)
    with o.open(req,timeout=25) as r:
        b=r.read()
        return json.loads(b) if b else r.status
def wait(f):
    for _ in range(45):
        try:
            v=f()
            if v:return v
        except (OSError,ValueError):pass
        time.sleep(1)
    raise RuntimeError('Vault readiness timeout')
def stop(p):
    p.terminate()
    try:p.wait(timeout=15)
    except subprocess.TimeoutExpired:p.kill();p.wait()
with (d/'log').open('w') as log:
    def start():return subprocess.Popen([exe,'server','-config='+str(cfg)],stdout=log,stderr=log)
    p=start()
    try:
        wait(lambda:api('sys/seal-status'))
        tmp=api('sys/init',{'secret_shares':1,'secret_threshold':1})
        assert api('sys/unseal',{'key':tmp['keys_base64'][0]})['sealed'] is False
        wait(lambda:api('sys/leader').get('is_self'))
        assert api('sys/storage/raft/snapshot-force',raw=(d/'source.snap').read_bytes(),token=tmp['root_token'])==204
        wait(lambda:api('sys/seal-status')['sealed'])
        stop(p);p=start()
        status=wait(lambda:api('sys/seal-status'))
        assert status['initialized'] and status['sealed']
        orig=json.loads((d/'recovery.json').read_text())
        for share in orig['unseal_keys'][:orig['unseal_threshold']]:
            state=wait(lambda:api('sys/unseal',{'key':share}))
        assert not state['sealed']
        mounts=wait(lambda:api('sys/mounts',token=orig['initial_root_token']).get('data'))
        assert {'kubernetes','consul','kv'}.issubset({m['type'] for m in mounts.values()})
        print('PASS: Vault recovery shares unsealed restored Raft; KV, Kubernetes and Consul mounts verified')
    finally:stop(p)
