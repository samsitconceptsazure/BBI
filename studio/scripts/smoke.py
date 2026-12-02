import json, urllib.request, urllib.error, os, uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
cfg=dict(line.split('=',1) for line in Path('.env').read_text().splitlines() if '=' in line)
base=os.getenv('BASE_URL','http://localhost:8080')+'/api'
def call(path,method='GET',data=None,token=None,expected=200):
 req=urllib.request.Request(base+path,data=json.dumps(data).encode() if data is not None else None,method=method,headers={'Content-Type':'application/json',**({'Authorization':'Bearer '+token} if token else {})})
 try:
  with urllib.request.urlopen(req) as r: assert r.status==expected; return json.load(r)
 except urllib.error.HTTPError as e:
  assert e.code==expected,(e.code,e.read()); return None
admin=call('/login','POST',{'username':'admin','password':cfg['ADMIN_PASSWORD']})['token']
photo=call('/login','POST',{'username':'photographer','password':cfg['PHOTOGRAPHER_PASSWORD']})['token']
call('/dashboard',token=photo,expected=403)
c=call('/customers','POST',{'name':'Smoke','email':str(uuid.uuid4())+'@example.invalid','phone':'0'},admin)
p=call('/records/photographers',token=admin)['items'][0]; pkg=call('/records/packages',token=admin)['items'][0]
b={'customer_id':c['id'],'photographer_id':p['id'],'package_id':pkg['id'],'starts_at':(datetime.now(timezone.utc)+timedelta(days=2,seconds=int(uuid.uuid4().hex[:5],16))).isoformat()}
s=call('/sessions','POST',b,admin); call('/sessions','POST',b,admin,409)
i=next(x for x in call('/records/invoices',token=admin)['items'] if x['session_id']==s['id'])
call('/payments','POST',{'invoice_id':i['id'],'amount':i['amount'],'reference':str(uuid.uuid4())},admin)
call('/payments','POST',{'invoice_id':i['id'],'amount':1,'reference':str(uuid.uuid4())},admin,400)
call('/sessions/'+str(s['id']),'PATCH',{'status':'completed'},photo)
print('Smoke checks passed')
