"""Send only changes from the just-published feed. Never log subscriptions."""
import hashlib, json, re
from urllib.parse import urlencode
from publish import request, PUBLIC
from pywebpush import webpush, WebPushException
from py_vapid import Vapid
from requests import Session

BASE=PUBLIC.removesuffix('public/')
ENDPOINT=re.compile(r'https://(?:fcm[.]googleapis[.]com/(?:fcm/send|wp)/|updates[.]push[.]services[.]mozilla[.]com/wpush/|web[.]push[.]apple[.]com/|[a-z0-9-]+[.]notify[.]windows[.]com/)[a-zA-Z0-9._~:/=-]+')
class NoRedirect(Session):
    def request(self,*args,**kw):
        kw['allow_redirects']=False
        return super().request(*args,**kw)

def topics(feed):
    found={}
    for i in feed['items']:
        ref=str(i.get('id') or i['url'])
        key=hashlib.sha256(ref.encode()).hexdigest()
        tags=found.setdefault(key,{})
        for field,label in [('opens','Registration'),('close','Closing date'),('deadline','Deadline'),('examDate','Exam date'),('exam','Exam schedule'),('admitDate','Admit card'),('resultDate','Result')]:
            if i.get(field):tags[field+str(i[field])]=label
        for n in [i]+i.get('notices',[]):
            title=n.get('title','')
            tags[n.get('url','')+' '+title]=n.get('stage') or 'Notice'
    return found

def changes(before,after):
    old=topics(before)
    result={}
    for key,entries in topics(after).items():
        if key not in old:continue
        labels=[v for k,v in entries.items() if k not in old[key]]
        if labels:result[key]=labels[0]
    return result

def notify(access,before,after):
    changed=changes(before,after)
    key=request(BASE+'server/push',token=access)['fields']['privateKey']['stringValue']
    vapid=Vapid.from_pem(key.encode())
    count=sent=expired=errors=0
    page=''
    with NoRedirect() as session:
        while True:
            params={'pageSize':200}
            if page:params['pageToken']=page
            batch=request(BASE+'alerts?'+urlencode(params),token=access)
            for record in batch.get('documents',[]):
                count+=1
                fields={k:v.get('stringValue','') for k,v in record.get('fields',{}).items()}
                matches=[changed[h] for h in set(fields.get('topics','').split(',')) if h in changed]
                if not matches or not ENDPOINT.fullmatch(fields.get('endpoint','')):continue
                subscription={'endpoint':fields['endpoint'],'keys':{k:fields[k] for k in ('auth','p256dh')}}
                try:
                    response=webpush(subscription_info=subscription,
                        data=json.dumps({'updates':len(matches),'stage':matches[0][:60]}),
                        vapid_private_key=vapid,vapid_claims={'sub':'https://examradar-686ed.web.app/'},
                        requests_session=session,ttl=21600,timeout=8)
                    if 200<=response.status_code<300:sent+=1
                    else:errors+=1
                except WebPushException as exc:
                    if getattr(exc.response,'status_code',0) in (404,410):
                        expired+=1
                        try:
                            request(BASE+'alerts/'+record['name'].split('/')[-1]+'?'+urlencode({'currentDocument.updateTime':record['updateTime']}),'PATCH',access,{'fields':{'topics':{'stringValue':''}}})
                        except Exception:errors+=1
                    else:errors+=1
                except Exception:errors+=1
            page=batch.get('nextPageToken')
            if not page:break
    print('Web push subscriptions, accepted, expired, errors',count,sent,expired,errors)
