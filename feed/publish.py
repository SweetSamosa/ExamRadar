"""Send only public data to existing Firestore documents using GitHub OIDC."""
import json, os, hashlib
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from urllib.error import HTTPError

ROOT = Path(__file__).resolve().parents[1]
PROVIDER = '//iam.googleapis.com/projects/932840170395/locations/global/workloadIdentityPools/examradar-sync/providers/github'
PUBLIC = 'https://firestore.googleapis.com/v1/projects/examradar-686ed/databases/(default)/documents/public/'

def request(url, method='GET', token=None, body=None):
    headers = {'Content-Type':'application/json'}
    if token:
        headers['Authorization']='Bearer '+token
    req=Request(url, data=json.dumps(body).encode() if body else None, method=method, headers=headers)
    try:
        with urlopen(req,timeout=30) as r:
            return json.load(r)
    except HTTPError as e:
        print('Cloud request failed', e.code, url.split('/')[2])
        raise RuntimeError('Check the workflow identity and document permissions') from None

def token():
    url=os.environ['ACTIONS_ID_TOKEN_REQUEST_URL']+'&'+urlencode({'audience':'https:'+PROVIDER})
    jwt=request(url,token=os.environ['ACTIONS_ID_TOKEN_REQUEST_TOKEN'])['value']
    args=dict(audience=PROVIDER,grantType='urn:ietf:params:oauth:grant-type:token-exchange',
              requestedTokenType='urn:ietf:params:oauth:token-type:access_token',
              scope='https://www.googleapis.com/auth/cloud-platform',
              subjectTokenType='urn:ietf:params:oauth:token-type:jwt',subjectToken=jwt)
    return request('https://sts.googleapis.com/v1/token','POST',body=args)['access_token']

def publish():
    access=token()
    for filename,name in [('feed','notices'),('boards','boards')]:
        data=json.loads((ROOT/'web'/(filename+'.json')).read_text(encoding='utf8'))
        rows=data['items'] if name=='notices' else data
        if not rows or not isinstance(rows,list) or any(not r.get('url','').startswith('https://') for r in rows):
            raise ValueError('Missing or unsafe data in '+name)
        raw=json.dumps(data,ensure_ascii=False,separators=(',',':'))
        if len(raw.encode())>950000:raise ValueError('Split the feed before the document size limit')
        version=data['checked'] if name=='notices' else hashlib.sha256(raw.encode()).hexdigest()
        current=request(PUBLIC+name)
        if current['fields']['version']['stringValue']==version:continue
        if name=='notices' and current['fields']['version']['stringValue']>version:
            raise ValueError('Refusing to replace a newer snapshot')
        fields={'payload':{'stringValue':raw},'version':{'stringValue':version}}
        url=PUBLIC+name+'?'+urlencode({'currentDocument.updateTime':current['updateTime']})
        request(url,'PATCH',access,{'fields':fields})
        if request(PUBLIC+name)['fields']!=fields:raise ValueError('Read-back mismatch')
        print('Published and verified',len(rows),name)
        if name=='notices':
            try:
                from push import notify
                notify(access,json.loads(current['fields']['payload']['stringValue']),data)
            except Exception as exc:
                print('::warning::Push dispatch failed',type(exc).__name__)
if __name__=='__main__':publish()
