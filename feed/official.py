"""Resolve discovery pages to public authority documents and portals only."""
from concurrent.futures import ThreadPoolExecutor
from datetime import date
import json, re, hashlib
from urllib.parse import urlparse, urljoin
from bs4 import BeautifulSoup
from national import DIRECTORY, collect

PUBLISHERS={'www.sarkariresult.com','www.govexamtracker.com','www.sarkariexam.com','www.indgovtjobs.in'}
HOSTS={urlparse(b['url']).hostname for b in json.loads(DIRECTORY.read_text(encoding='utf8'))}
HOSTS.update({'www.admissions.nid.edu','www.natboard.edu.in','webmail.natboard.edu.in','ibps.in','ibpsreg.ibps.in','www.pspcl.in'})

def allowed(url):
    try:
        p=urlparse(url)
        return (p.scheme=='https' and p.netloc==p.hostname and
            (p.hostname.endswith(('.gov.in','.nic.in','.ac.in','.res.in')) or p.hostname in HOSTS) and
            not re.search(r'https?[:%]|redirect|[\\\s]',p.query+p.path+p.fragment,re.I))
    except (ValueError,AttributeError):
        return False

def extract(raw, base):
    items={}
    for a in BeautifulSoup(raw,'html.parser').select('a[href]'):
        url=urljoin(base,a['href'].strip().replace(' ','%20'))
        if len(url)>600 or not allowed(url):continue
        path=urlparse(url).path.lower()
        label=' '.join((a.find_parent('tr') or a).stripped_strings)[:200]
        if path.endswith('.pdf') or '/-/image/' in path:
            kind='Document'
        elif re.search(r'apply online|registration link|application form',label,re.I):
            kind='Application portal'
        elif re.search(r'website|official|portal|admit card|download|result|notification|click here',label,re.I):
            kind='Official site'
        else:continue
        items.setdefault(url,kind)
    return [{'url':u,'kind':k} for kind in ('Document','Application portal','Official site')
            for u,k in list((u,k) for u,k in items.items() if k==kind)[:4]]

def resolve(row):
    url=row['url']
    try:
        if urlparse(url).netloc not in PUBLISHERS or not url.startswith('https://') or '#:~:' in url:return []
        return extract(collect(url),url)
    except Exception:return []

def key(row):
    return hashlib.sha256(row['url'].encode()).hexdigest()[:32]

def enrich_links(result,old):
    cache=DIRECTORY.parents[1]/'feed/link_cache.json'
    stored=json.loads(cache.read_text(encoding='utf8')) if cache.exists() else {}
    today=date.fromisoformat(result['checked'][:10])
    for row in old.get('items',[]):
        if row.get('officialLinks') and row.get('linkChecked'):
            stored[key(row)]=[row['linkChecked'],row['officialLinks']]
    pending=[]
    for row in result['items']:
        if row.get('sourceType')!='publisher':continue
        row.pop('officialLinks',None)
        stamp,links=stored.get(key(row),[None,[]])
        age=(today-date.fromisoformat(stamp)).days if stamp else 999
        if 0<=age<=7:
            row['officialLinks']=[l for l in links if allowed(l['url'])]
            row['linkChecked']=stamp
        if age>=2:pending.append(row)
    with ThreadPoolExecutor(4) as pool:
        for row,links in zip(pending,pool.map(resolve,pending)):
            if links:
                row.update(officialLinks=links,linkChecked=str(today))
