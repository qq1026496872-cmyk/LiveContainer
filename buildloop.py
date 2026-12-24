import json,time,urllib.request
tok=open('/home/hatch/workspace/games/musou/gh_pat.txt').read().strip()
def req(method,p,data=None):
    for i in range(5):
        try:
            r=urllib.request.Request('https://api.github.com'+p,method=method,
              data=json.dumps(data).encode() if data else None,
              headers={'Authorization':'Bearer '+tok,'User-Agent':'muse'})
            with urllib.request.urlopen(r,timeout=30) as resp:
                body=resp.read(); return json.loads(body) if body else {}
        except Exception:
            time.sleep(10)
    return {}
for attempt in range(10):
    runs=req('GET','/repos/qq1026496872-cmyk/LiveContainer/actions/runs?per_page=1')['workflow_runs']
    run=runs[0]
    if run['status']=='completed' and run.get('conclusion')!='success':
        req('POST','/repos/qq1026496872-cmyk/LiveContainer/actions/workflows/guo-build.yml/dispatches',{'ref':'guo-3.8'})
        time.sleep(15)
        run=req('GET','/repos/qq1026496872-cmyk/LiveContainer/actions/runs?per_page=1').get('workflow_runs',[{}])[0]
    print('attempt',attempt+1,'run',run['id'],run['head_branch'],flush=True)
    while True:
        r=req('GET',f"/repos/qq1026496872-cmyk/LiveContainer/actions/runs/{run['id']}")
        if r.get('status')=='completed': break
        time.sleep(30)
    print('result',r.get('conclusion'),flush=True)
    jobs=req('GET',f"/repos/qq1026496872-cmyk/LiveContainer/actions/runs/{run['id']}/jobs").get('jobs',[])
    job=jobs[0] if jobs else {}
    if r.get('conclusion')=='success':
        arts=req('GET',f"/repos/qq1026496872-cmyk/LiveContainer/actions/runs/{run['id']}/artifacts").get('artifacts',[])
        for a in arts: print('ARTIFACT',a['id'],a['name'],a['size_in_bytes'],flush=True)
        break
    if job.get('conclusion')=='failure':
        print('REAL FAILURE job',job.get('id'),flush=True); break
    time.sleep(20)
