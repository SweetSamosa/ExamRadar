"""Gather official notices per programme. Never treat a link as a live window."""
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from pathlib import Path
from urllib.parse import urlparse,urljoin
import re,json
from bs4 import BeautifulSoup
from national import collect
from official import allowed

ROOT=Path(__file__).parent
# An authority can host unrelated examinations. Restrict shared-page links to the named exam.
PAGES={
 'CUET PG':'https://exams.nta.nic.in/cuet-pg/',
 'CMAT':'https://cmat.nta.nic.in/',
 'NIFT Entrance Exam':'https://exams.nta.nic.in/niftee/',
 'UCEED':'https://www.uceed.iitb.ac.in/2027/',
 'CEED':'https://www.ceed.iitb.ac.in/2027/',
 'WBJEE':'https://wbjeeb.nic.in/wbjee/',
 'JENPAS UG':'https://wbjeeb.nic.in/jenpas-ug/',
 'WB JECA':'https://wbjeeb.nic.in/jeca/',
 'TANCET':'https://tancet.annauniv.edu/tancet/',
 'NEST':'https://www.nestexam.in/?id=20',
}
RULES={
 'AIIMS Nursing':r'b\.?\s*sc.*nurs','AIIMS M.Sc Nursing':r'm\.?\s*sc.*nurs',
 'JKBOPEE B.Sc Nursing':r'b\.?\s*sc.*nurs',
 'NID Entrance Exam':r'\b(dat|nid|admission|design)\b',
 'KCET':r'ugcet|kcet','Karnataka PGCET':r'\bpgcet',
 'GPAT':r'\bgpat','NEET PG':r'neet[\s-]*pg',
 'KEAM':r'\bkeam','Kerala LLB 5 Year':r'(five|5).*ll\.?b','Kerala LLB 3 Year':r'(three|3).*ll\.?b',
 'MHT CET':r'mht[\s-]*cet','MHCET Law':r'law|ll\.?b',
 'MAH MCA CET':r'\bmca\b','MAH BHMCT CET':r'bhmct','MAH MHMCT CET':r'mhmct',
 'AP ICET':r'\bicet','AP EAPCET':r'eapcet','AP EdCET':r'edcet',
 'BCECE':r'\bbcece\b(?![\s-]*(?:le|lateral))','JCECE':r'jcece\b|agriculture',
 'WBJEE':r'wbjee\b|information bulletin|counselling schedule',
 'JENPAS UG':r'jenpas|information bulletin','WB JECA':r'jeca|information bulletin'
}
TYPES=[
 ('Correction',r'correction|corrigendum|rectification|edit window'),
 ('Extension',r'extend|extension|last date'),
 ('Admit card',r'admit card|hall ticket'),
 ('Exam city',r'city (?:intimation|allotment)|examination city'),
 ('Answer key',r'answer key'),
 ('Result',r'\bresults?\b|score ?card|rank card|merit list'),
 ('Schedule',r'schedule|time ?table|important dates|exam(?:ination)? date|reschedul|postpon'),
 ('Counselling',r'counsell?ing|seat allotment|seat matrix|selection list'),
 ('Registration',r'registrat|application form|inviting online|apply online'),
 ('Eligibility',r'eligibility|qualifying criteria'),
 ('Information',r'handbook|brochure|bulletin|prospectus|syllabus|marking scheme|instructions|frequently asked|help cent'),
 ('Notice',r'advisory|clarification|press release|notification|public notice|withdraw|cancellation|rejected application|collecting certificates')
]
def stage(title):
    return next((s for s,p in TYPES if re.search(p,title,re.I)),None)

def extract(page,raw,name,level,year):
    soup=BeautifulSoup(raw,'html.parser')
    if not soup.title or re.search('access denied|error 403|challenge|just a moment',soup.title.get_text(),re.I):
        raise ValueError('Not an exam portal')
    found={}
    for a in soup.select('a[href]'):
        href=a['href'].strip()
        if not href or href.startswith(('#','javascript:')):continue
        url=urljoin(page,href.replace(' ','%20'))
        if not allowed(url) or len(url)>520 or re.search('signatur|x-amz|token=|logout',url,re.I):continue
        title=' '.join(a.stripped_strings)
        if title.lower() in ('click here','download','view','pdf','view details'):
            parent=a.find_parent('tr') or a.parent
            title=' '.join(parent.stripped_strings)
        title=' '.join(title.split())
        if not 8<=len(title)<=380 or re.search(r'privacy|tender|recruitment|archive|^(?:public )?notices?$|grievance|mock test|post diploma|working professional|ph\.?d\b|nri\b|replica|sample paper|previous year',title,re.I):continue
        if name in RULES and not re.search(RULES[name],title,re.I):continue
        if name in ('AILET','CLAT','NID Entrance Exam','NIFT Entrance Exam'):
            ug=bool(re.search(r'\bug\b|b\.?\s*des|ll\.?b',title,re.I))
            pg=bool(re.search(r'\bpg\b|m\.?\s*des|ll\.?m',title,re.I))
            if ug!=pg and ((level==2)!=ug):continue
        years=[int(v) for v in re.findall(r'(?<!\d)20[12]\d(?!\d)',title)]
        if years and max(years)<year:continue
        kind=stage(title)
        if name in ('KCET','Karnataka PGCET','Kerala LLB 3 Year','Kerala LLB 5 Year') and not kind:kind='Information'
        if not kind:continue
        if name=='BCECE' and '[LE]' in title:continue
        if name=='NIFT Entrance Exam' and re.search('NLEA|artis',title,re.I):continue
        if name=='JEECUP' and 'Joint Entrance Examination Council' in title:continue
        if re.search('is live|apply now',title,re.I):
            title=re.split('is live|apply now',title,flags=re.I)[0].strip()
        found.setdefault(url,dict(title=title,url=url,stage=kind))
    return list(found.values())[:16]

def read_pages(guides,fetch):
    def one(url):
        try:return fetch(url)
        except Exception:return None
    pages={url for g in guides for url in [g['url'],PAGES.get(g['name'].split(' · ')[0])] if url}
    with ThreadPoolExecutor(6) as pool:return dict(zip(sorted(pages),pool.map(one,sorted(pages))))

def enrich_guides(result,old,fetch=collect):
    today=result['checked'][:10]
    year=int(today[:4])
    guides=[r for r in result['items'] if r.get('sourceType')=='guide']
    pages=read_pages(guides,fetch)
    previous={r['id']:r for r in old.get('items',[]) if r.get('sourceType')=='guide'}
    cache=ROOT/'guide_snapshot.json'
    baseline=json.loads(cache.read_text(encoding='utf8')) if cache.exists() else {}
    reviewed=json.loads((ROOT/'guide_notes.json').read_text(encoding='utf8'))
    for g in guides:
        name=g['name'].split(' · ')[0]
        base=g['url']
        page=PAGES.get(name,base)
        g['url']=page
        key=g['id']
        details=reviewed.get(g['name'],reviewed.get(name,{})) if year<=2027 else {}
        g['detail']=details.get('detail','Check the official portal for course requirements and current dates.')
        updates={}
        for url in dict.fromkeys([page,base] if name not in ('CMAT','CUET PG','NIFT Entrance Exam','WBJEE','JENPAS UG','WB JECA') else [page]):
            if not pages.get(url):continue
            try:current=extract(url,pages[url],name,g['level'],year)
            except ValueError:continue
            for item in current:
                if not (url!=page and item['url']==page):updates[item['url']]=dict(item,seen=today)
        g['portalCheck']=today if updates else None
        for src in (page,base):
            if not pages.get(src):continue
            wording=' '.join(' '.join(BeautifulSoup(pages[src],'html.parser').stripped_strings).split())
            if name=='JEE Advanced':
                m=re.search(r'will be held on ([A-Za-z]+ \d{1,2}, 20\d{2})',wording)
            elif name=='IISER IAT':
                m=re.search(r'IAT 20\d{2} Exam: ([A-Za-z]+ \d{1,2}, 20\d{2})',wording)
            else:continue
            if m:
                from datetime import datetime
                try:announced=datetime.strptime(m[1],'%B %d, %Y').date().isoformat()
                except ValueError:continue
                g['examDate']=announced
                g['portalCheck']=today
                updates[src]=dict(url=src,stage='Schedule',title=name+' • Examination date '+announced,seen=today)
            break
        for item in details.get('links',[]):
            if allowed(item['url']):
                updates.setdefault(item['url'],dict(item,seen='2026-12-26'))
        for k in ('examDate','resultDate','admitDate','opens','close'):
            if k in details:g.setdefault(k,details[k])
        for item in previous.get(key,{}).get('notices',[])+baseline.get(key,[]):
            if not allowed(item['url']) or item['url'] in updates:continue
            age=(date.fromisoformat(today)-date.fromisoformat(item['seen'])).days
            if 0<=age<=60 and date.fromisoformat(item['seen']).year>=year-1:updates[item['url']]=dict(item,cached=True)
        g['notices']=list(updates.values())[:24]
        for note in g['notices']:
            note['archive']=bool(re.search(r'\b2026\b',note['title']) and not re.search(r'\b2027\b',note['title']) and year>=2026 and name in {'CUET PG','CMAT','JEE Main','NIFT Entrance Exam','CLAT','NEST','AILET'})
        if not details and g['notices']:
            g['detail']='Check the official notices below for dates and course requirements.'
        if g.get('resultDate') and (date.fromisoformat(today)-date.fromisoformat(g['resultDate'])).days>=15:
            g.pop('resultDate')
            g['notices']=[n for n in g['notices'] if n['stage']!='Result']
            g['detail']='Check the official portal for the next admission cycle.'
        result['boards'][key]='Official notices' if g['portalCheck'] else 'Reviewed references' if g['notices'] else 'No notices confirmed'

