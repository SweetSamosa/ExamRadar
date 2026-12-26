"""Run from any directory. Only public notices go into the web folder."""
from datetime import datetime,timezone,timedelta
from urllib.request import urlopen,Request
from urllib.parse import urljoin,urlparse
from pathlib import Path
import json,re,io,hashlib,os
import sys
sys.path.insert(0,str(Path(__file__).with_name('vendor.zip')))
from bs4 import BeautifulSoup
from pypdf import PdfReader
from catalog import enrich
from official import enrich_links
from entrances import append_entrances
from guide_updates import enrich_guides
from national import append_national,decode
from discovery import discover
from central import append_central, supplement
from regional import add_regional

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'web/feed.json'
SITES={'NTA':'https://nta.ac.in/NoticeBoardArchive','BPSC':'https://bpsc.bihar.gov.in/'}
IST=timezone(timedelta(hours=5,minutes=30))
CUET='https://nta.ac.in/Download/Notice/Notice_20261221224400.pdf'

def fetch(url):
    with urlopen(Request(url,headers={'User-Agent':'ExamRadar/0.1 (public notice reader)'}),timeout=25) as r:
        if urlparse(r.url).scheme!='https' or urlparse(r.url).hostname!=urlparse(url).hostname:
            raise ValueError('Unexpected redirect')
        return decode(r.read(12_000_000),12_000_000)

def parse(site,raw):
    soup=BeautifulSoup(raw,'html.parser')
    seen=set()
    for a in soup.select('a.orange-text[href]' if site=='NTA' else 'a[href]'):
        url=urljoin(SITES[site],a['href'])
        u=urlparse(url)
        if u.scheme!='https' or u.hostname!=urlparse(SITES[site]).hostname or not u.path.lower().endswith('.pdf') or url in seen: continue
        el=a.find_parent('tr').find('content') if site=='NTA' else a
        if not el:continue
        title=' '.join(el.get_text(' ',strip=True).split())
        if len(title)<12:continue
        seen.add(url)
        category='Jobs' if site=='BPSC' or re.search(r'UGC.?NET|recruitment',title,re.I) else 'Entrance'
        stage=next((s for p,s in [(r'extension|extended','Extension'),(r'correction','Correction'),(r'admit card','Admit card'),(r'result|scorecard','Result'),(r'inviting online','Applications'),(r'city','Exam city'),(r'schedule','Schedule')] if re.search(p,title,re.I)),'Notice')
        yield dict(title=title,url=url,site=site,category=category,stage=stage)
        if len(seen)>=60:break

def reconcile(evidence):
    # One origin per distinct underlying record, including any mirrors.
    dates={e['deadline'] for e in evidence}
    if len(dates)!=1:return {'status':'Review required'}
    date=datetime.fromisoformat(dates.pop())
    if date.tzinfo is None:raise ValueError('Missing time zone')
    independent=len({e['origin'] for e in evidence})>1 and len({e['url'] for e in evidence})>1
    return dict(deadline=date.isoformat(),status='Cross-checked' if independent else 'One official record',sources=[e['url'] for e in evidence])

def read_cuet(raw):
    if hashlib.sha256(raw).hexdigest()!='d49c151bda49142e16e86e05ae640fab764339b3609515bbf9b6c6367d59838b':
        raise ValueError('CUET document changed')
    page=' '.join(PdfReader(io.BytesIO(raw)).pages[0].extract_text().split())
    m=re.search(r'21 December 2026 to (\d+ \w+ \d{4})\s*\(up to (\d+:\d+ [AP]M)\)',page)
    end=datetime.strptime(' '.join(m.groups()),'%d %B %Y %I:%M %p').replace(tzinfo=IST)
    return dict(origin='CUET-PG-2027-registration',url=CUET,deadline=end.isoformat())

def main():
    old=json.loads(OUT.read_text(encoding='utf8')) if OUT.exists() else {}
    now=datetime.now(IST).isoformat(timespec='seconds')
    result=dict(checked=now,items=[],health={})
    issues=[]
    for site,url in SITES.items():
        try:
            items=list(parse(site,fetch(url)))
            if not items:items=list(parse(site,fetch(url)))
            if not items:raise ValueError('No notices')
            result['health'][site]=now
        except Exception as exc:
            issues.append(f'{site} {exc}')
            items=[i for i in old.get('items',[]) if i['site']==site]
            result['health'][site]=None
            for i in items:
                i.pop('deadline',None)
                for key in ('close','pay','opens'):i.pop(key,None)
                i['status']='Stale'
        if site=='NTA' and result['health'][site]:
            for index,item in enumerate(items):
                if item['url']!=CUET:continue
                try:
                    if any(re.search('CUET',j['title'],re.I) and re.search('extension|revis|postpon|cancel|resched',j['title'],re.I) for j in items[:index]):
                        raise ValueError('Check newer CUET notice')
                    evidence=[read_cuet(fetch(CUET))]
                    for record in json.loads((ROOT/'feed/reviewed.json').read_text()):
                        if record['notice']==CUET:
                            if urlparse(record['url']).hostname not in ('nta.gov.in','nta.ac.in') or not record['url'].startswith('https://'):raise ValueError('Check source')
                            if hashlib.sha256(fetch(record['url'])).hexdigest()!=record['sha256']:raise ValueError('Source changed')
                            evidence.append(record)
                    item.update(reconcile(evidence))
                    if 'deadline' not in item:raise ValueError('Dates disagree')
                    item.update(opens='2026-12-21',detail='CUET PG 2027 • Postgraduate admissions by computer-based test. Regular registration and payment close together. The tentative late-fee window runs 12–15 January (₹500 extra). Corrections are scheduled for 16–18 January. Check page 1 for changes.')
                except Exception as exc:
                    item.pop('deadline',None)
                    item['status']='Review required'
                    issues.append(str(exc))
        result['items']+=items
    if not any(result['health'].values()):raise RuntimeError(issues)
    enrich(result,old,fetch,issues)
    append_national(result)
    add_regional(result)
    append_central(result)
    discover(result,old)
    supplement(result,json.loads((ROOT/'feed/official_cache.json').read_text(encoding='utf8')))
    enrich_links(result,old)
    from recruitment import extend
    extend(result,old)
    from rounds import enrich_rounds
    enrich_rounds(result)
    append_entrances(result)
    enrich_guides(result,old)
    print(len(result['items']),result['health'],issues)
    temp=OUT.with_suffix('.tmp')
    temp.write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
    os.replace(temp,OUT)
    if issues:raise SystemExit(1)
if __name__=='__main__':main()
