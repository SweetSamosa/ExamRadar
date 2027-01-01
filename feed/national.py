"""Look for dated notices on public PSC and recruitment pages. Links alone never mean open."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import urlparse,urljoin
from urllib.request import urlopen,Request
from datetime import datetime,date,timedelta
import hashlib,io,re,json,gzip
from bs4 import BeautifulSoup
from pypdf import PdfReader

DIRECTORY=Path(__file__).resolve().parents[1]/'web/boards.json'
CBSE='https://www.cbse.gov.in/cbsenew/recruitment.html'
DEPUTATION=urljoin(CBSE,'documents/Detailed_Notification_17122026.pdf')
IBPS='https://www.ibps.in/'

def sources():
    for b in json.loads(DIRECTORY.read_text(encoding='utf8')):
        if b['kind']=='Public service' and b['state']!='Bihar':
            yield b['state']+' PSC',b['state'],b['url']
    yield 'IBPS','Central',IBPS
    yield 'CBSE','Central',CBSE

def decode(raw,limit):
    if raw.startswith(b'\x1f\x8b'):
        with gzip.GzipFile(fileobj=io.BytesIO(raw)) as stream:
            return stream.read(limit)
    return raw

def collect(url):
    with urlopen(Request(url,headers={'User-Agent':'ExamRadar/0.3 public exam notice reader'}),timeout=8) as response:
        final=urlparse(response.url)
        if final.scheme!='https' or final.hostname.removeprefix('www.')!=urlparse(url).hostname.removeprefix('www.'):
            raise ValueError('Unrecognised redirect')
        return decode(response.read(3_000_000),3_000_000)

def notice_years(today):
    """Allow the previous exam cycle for the first 60 calendar days of the year."""
    years={str(today.year),str(today.year+1)}
    if (today-date(today.year,1,1)).days<60:
        years.add(str(today.year-1))
    return years

def parse_board(site,state,url,raw,today):
    soup=BeautifulSoup(raw,'html.parser')
    rows={}
    eligible=notice_years(today)
    for a in soup.select('a[href]'):
        href=urljoin(url,a['href'].strip())
        parts=urlparse(href)
        if parts.scheme!='https' or parts.hostname!=urlparse(url).hostname or not parts.path.lower().endswith('.pdf'):continue
        title=' '.join(a.get_text(' ',strip=True).split())
        if href==DEPUTATION:title='CBSE recruitment on deputation • 2026'
        if len(title)<20 or len(title)>460 or not re.search(r'exam|notif|recruit|advt|advertis|appoint|vacanc|applicat|corrigendum|interview|answer key',title,re.I):continue
        if irrelevant(title):continue
        years=re.findall(r'20(?:1[0-9]|2[0-9]|3[0-9])',title+' '+parts.path)
        if eligible.isdisjoint(years):continue
        rows[href]=dict(id=href,title=title,url=href,site=site,state=state,name=site+' • '+title[:58],stage='Notice',level=0,category='Jobs',status='Official listing • Check PDF for dates')
        if len(rows)>=16:break
    return list(rows.values())

def verify_cbse(row,raw):
    if hashlib.sha256(raw).hexdigest()!='f59dc84ad88d95393ca325d3da70c51a35d65668dc238d156d40cf69b5f299b4':raise ValueError('Revised notice')
    text=' '.join(PdfReader(io.BytesIO(raw)).pages[0].extract_text().split())
    match=re.search(r'Online application to be submitted w.e.f. ([\d.]+) to ([\d.]+) ',text)
    start,end=[datetime.strptime(s,'%d.%m.%Y').date().isoformat() for s in match.groups()]
    row.update(name='CBSE • Deputation',stage='Applications',opens=start,close=end,level=3,apply=CBSE,
        status='One official record • page 1',detail='Five posts across four roles. Online submission only. The initial deputation is three years.',
        eligibility='For serving officers meeting the role-specific criteria. Maximum age 56 on the closing date. See pages 6–9 for service, qualification and experience requirements.')

def check(args):
    site,state,url,today=args
    try:
        page=collect(url)
        items=parse_board(site,state,url,page,today)
        for row in items:
            if row['url']==DEPUTATION:
                try:
                    # Earlier campaigns on the same page have their own extensions.
                    preceding=page.split(b'Detailed_Notification_17122026.pdf')[0]
                    if re.search(rb'(?:corrigendum|extension).{0,80}deputation',preceding,re.I):raise ValueError('Review')
                    verify_cbse(row,collect(DEPUTATION))
                except Exception:row['status']='Review required'
        return site,items,'Notices found' if items else 'No matching notices'
    except Exception:return site,[],'Unavailable'

def irrelevant(title):
    return bool(re.search(r'final result|annual report|tender|instruction manual|syllabus|request for proposal|\bRFP\b|advisory committee|refund of fees|invites applications for approval|empanelment of observers|awareness seminar',title,re.I))

def more_sources():
    """Read public announcement pages from the directory, once per host."""
    seen={'www.ibps.in','www.cbse.gov.in','nta.ac.in','bpsc.bihar.gov.in'}
    for board in json.loads(DIRECTORY.read_text(encoding='utf8')):
        url=board['url']
        host=urlparse(url).hostname
        if host in seen or board['kind']=='Public service':continue
        if not host.endswith(('.gov.in','.nic.in','.ac.in','.edu.in','.res.in')):continue
        seen.add(host)
        yield board

def regional(args):
    b,today=args
    url=b['url']
    site=b['name']
    try:
        raw=collect(url)
        matches=parse_board(site,b['state'],url,raw,today)
        if b['kind']=='School':matches=[m for m in matches if re.search('recruit|entrance|admission|eligibility test',m['title'],re.I)]
        for m in matches:
            if b['kind']=='Entrance' or re.search('entrance|admission',m['title'],re.I):m['category']='Entrance'
            m['name']=m['title'][:78]
            m['sourceType']='regional'
        return site,matches[:5],'Notices found' if matches else 'No matching notices'
    except Exception:return site,[],'Unavailable'

def append_national(result):
    today=date.fromisoformat(result['checked'][:10])
    result['boards']={}
    with ThreadPoolExecutor(max_workers=8) as executor:
        for site,items,status in executor.map(check,[(*entry,today) for entry in sources()]):
            result['boards'][site]=status
            result['items'].extend(i for i in items if i['id'] not in result['results'])
    known={i['url'] for i in result['items']}
    with ThreadPoolExecutor(max_workers=10) as executor:
        for site,items,status in executor.map(regional,[(b,today) for b in more_sources()]):
            result['boards'][site]=status
            for i in items:
                if i['url'] not in known and i['id'] not in result['results']:
                    known.add(i['url'])
                    result['items'].append(i)
