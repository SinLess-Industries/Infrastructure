#!/usr/bin/python3
import hashlib,json,os,pathlib,ssl,subprocess,tempfile,urllib.request
from datetime import datetime,timezone
from urllib.error import HTTPError,URLError
from urllib.parse import quote

cfg=pathlib.Path('/etc/consul-offsite')
credentials=pathlib.Path(os.environ['CREDENTIALS_DIRECTORY'])
token=(credentials/'consul.token').read_text().strip()
r2=json.loads((credentials/'r2.json').read_text())
ctx=ssl.create_default_context(cafile=str(cfg/'consul-ca.crt'))
nodes=[f'https://10.42.0.{n}:8501' for n in (248,249,250)]
endpoint='https://9517bf561f1f713ab87d1523193c7cc5.r2.cloudflarestorage.com'
bucket='sinless-consul-offsite'
recipient='age1z297fy2mkshg2gskch5d2y7x4hksszcpfr35qyzkwnj9apwkpq3s84ecn7'

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs):
        raise RuntimeError('Unexpected Consul redirect')
opener=urllib.request.build_opener(NoRedirect(),urllib.request.HTTPSHandler(context=ctx),urllib.request.ProxyHandler({}))
def vault(node,path,body=None,auth=False):
    req=urllib.request.Request(node+'/v1/'+path,data=body,
      headers={'X-Consul-Token':token} if auth else {})
    try:
        return opener.open(req,timeout=90 if auth else 5)
    except HTTPError as error:
        if auth: print('Consul HTTP:',error.code,error.read(200).decode(errors='replace'),flush=True)
        raise

def r2_request(method,key,file=None):
    assert len(r2['access'])==32 and len(r2['secret'])==64
    conf='user = "'+r2['access']+':'+r2['secret']+'"\n'
    cmd=['/usr/bin/curl','--config','-','--fail','--silent','--show-error','--connect-timeout','10','--max-time','120','--retry','2','--aws-sigv4','aws:amz:auto:s3','--request',method]
    if method=='PUT': cmd+=['--upload-file',str(file)]
    if method=='GET': cmd+=['--output',str(file)]
    cmd+=[f'{endpoint}/{bucket}/{quote(key,safe="/")}']
    subprocess.run(cmd,input=conf,text=True,check=True)

def sha(path):
    with path.open('rb') as f: return hashlib.file_digest(f,'sha256').digest()

def main():
    node=None
    for h in nodes:
        try:
            with vault(h,'status/leader') as res:
                state=json.load(res)
            if state:
                leader_host, separator, raft_port = state.rpartition(':')
                if not separator or raft_port != '8300':
                    continue
                candidate=f'https://{leader_host}:8501'
                if candidate not in nodes:
                    continue
                node=candidate
                break
        except (HTTPError,URLError,TimeoutError):
            continue
    if node is None: raise RuntimeError('No healthy Consul quorum')
    key='consul/raft/'+datetime.now(timezone.utc).strftime('%Y/%m/%d/consul-%Y%m%dT%H%M%SZ.raft.snap.age')
    with tempfile.TemporaryDirectory(dir=os.environ['RUNTIME_DIRECTORY']) as d:
        enc=pathlib.Path(d)/'snapshot.age'
        check=pathlib.Path(d)/'readback.age'
        with vault(node,'snapshot',auth=True) as response:
            p=subprocess.Popen(['/usr/bin/age','-r',recipient,'-o',str(enc)],stdin=subprocess.PIPE)
            try:
                total=0
                while chunk:=response.read(1024*1024):
                    p.stdin.write(chunk); total+=len(chunk)
                p.stdin.close()
                if p.wait(timeout=60) or total==0:
                    raise RuntimeError('Snapshot encryption failed')
            finally:
                if p.poll() is None:
                    p.kill(); p.wait()
        r2_request('PUT',key,enc)
        r2_request('GET',key,check)
        if sha(enc)!=sha(check):
            raise RuntimeError('R2 readback digest mismatch')
        state=pathlib.Path(os.environ['STATE_DIRECTORY'])
        tmp=state/'latest.tmp'
        tmp.write_text(json.dumps({'object':key,'sha256':sha(enc).hex(),'bytes':enc.stat().st_size})+'\n')
        tmp.replace(state/'latest.json')
        print(f'Verified cloud readback: {key} ({enc.stat().st_size} bytes)')

if __name__=='__main__':
    main()
