import sys,json,collections
sys.path.insert(0,'/home/hatch/workspace/custom-connectors/custom.github-push/bin')
from github_push import req
sha=sys.argv[1]
s,h,b=req(f'https://api.github.com/repos/Cukurikik/Hutatsu/actions/runs?head_sha={sha}&per_page=20')
for r in json.loads(b)['workflow_runs']:
 print(r['name'],r['id'],r['status'],r['conclusion'])
 if r['name'] in ('CI','Native tests (Android unit + JS harness + server Python)'):
  s,h,b=req(f"https://api.github.com/repos/Cukurikik/Hutatsu/actions/runs/{r['id']}/jobs?per_page=100")
  d=json.loads(b); print(' ',dict(collections.Counter((j['status'],j['conclusion']) for j in d['jobs'])))
  for j in d['jobs']:
   if j['conclusion'] not in (None,'success'): print('  FAIL',j['name'],j['id'])
