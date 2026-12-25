"""Source-labelled application discovery. Publisher dates never set LIVE."""
from concurrent.futures import ThreadPoolExecutor
from datetime import date,datetime,timedelta
import hashlib,json,re
from urllib.parse import urlparse,quote
from xml.etree import ElementTree
from bs4 import BeautifulSoup
from national import DIRECTORY,collect,irrelevant

SR='https://www.sarkariresult.com/'
RSS='https://www.indgovtjobs.in/feeds/posts/default?alt=rss&max-results=120'
ALIASES={
 'UP Polytechnic|JEECUP|Prayagraj|Atal Awasiya|CIHTS|Sainik School Amethi':'Uttar Pradesh',
 'KEA Lecturer':'Karnataka','J&K Bank|JKDFC':'Jammu and Kashmir','KIITEE':'Odisha','Sainik School Korukonda':'Andhra Pradesh',
 'MDL|ASRB|IIIT|ICAR|Bank of Baroda|National Seeds|NLC|NPC|NCMEI|BHEL|SECI|ICHR|TDSAT|DVC|RCFL|Oriental Insurance|GBPIHED|India Seeds|MFL|IDBI Bank':'Central',
 'UPPSC|UPSSSC|UPTET|UP Police|UPSRTC|Allahabad High Court|UP HJS|UPPRPB':'Uttar Pradesh',
 'BSSC|BTSC|BPSC|BSEB|CSBC|BPSSC':'Bihar','CGSSB|CGPSC|CG Vyapam':'Chhattisgarh',
 'APSC|SLPRB':'Assam','HPRCA|HPPSC':'Himachal Pradesh','RSMSSB|RPSC|RSSB':'Rajasthan',
 'MPPSC|MPESB|MP Police':'Madhya Pradesh','UKPSC|UKSSSC':'Uttarakhand',
 'DSSSB|Delhi Police':'Delhi','JSSC|JPSC':'Jharkhand','HSSC|HPSC':'Haryana',
 'OSSSC|OSSC|OPSC':'Odisha','TSPSC|TGPSC':'Telangana','WBPSC|WBJEE':'West Bengal',
 'GSSSB':'Gujarat','TNPSC|TNUSRB':'Tamil Nadu','JKSSB|JKPSC':'Jammu and Kashmir',
 'UPSC|SSC CGL|SSC CHSL|NTA|Railway|Indian Navy|Indian Coast Guard|IBPS|SBI|NABARD|UIIC|CRPF|DRDO|CBSE|AIIMS|NTPC|SEBI|RRC|RRB|IPPB|CSIR|BEL|BSF|Indian Army|Indian Air Force|IOCL|NHPC|IIT|IIM|NIT|NIPER|OICL|LIC|CISF|ISRO|EPFO|ESIC|RBI':'Central'}
REGIONS=sorted({i['state'] for i in json.loads(DIRECTORY.read_text(encoding='utf8'))}-{'Central'},key=len,reverse=True)

def jurisdiction(name):
    for pat,state in ALIASES.items():
        if re.search(r'\b(?:'+pat+r')\b',name,re.I):return state
    return next((s for s in REGIONS if re.search(r'\b'+re.escape(s)+r'\b',name,re.I)),'Other')

def candidate(title,url,category,provider,today):
    host=urlparse(url)
    if host.scheme!='https' or host.hostname not in ['www.sarkariresult.com','www.indgovtjobs.in'] or host.username:return
    hit=re.search(r'Last Date\s*:?\s*(\d{1,2})[/-](\d{1,2})[/-](20\d\d)',title,re.I)
    if not hit:return
    try:closing=date(int(hit[3]),int(hit[2]),int(hit[1]))
    except ValueError:return
    if not today<=closing<=today+timedelta(days=150):return
    raw=title[:hit.start()].strip(' |:-')
    if re.search('admit card|result out|answer key|CUET PG|BPSC AEDO|BPSC Exploration|UIIC Assistant|United Insurance UIIC|NIT Warangal Non',raw,re.I):return
    name=re.split(r'\s+(?:online form|apply online|recruitment 20|admission online)',raw,flags=re.I)[0].strip(' |-')
    if len(name)<5:return
    return dict(id=url,name=name[:80],title=raw,url=url,state=jurisdiction(name),site=provider,stage='Check dates',
        category=category,level=0,reportedClose=closing.isoformat(),sourceType='publisher',
        status='Publisher listing only. Confirm dates and eligibility with the organising authority.')

def parse_index(data,category,today):
    if category=='RSS':
        for i in ElementTree.fromstring(data).findall('.//item'):
            row=candidate(i.findtext('title') or '',i.findtext('link') or '','Jobs','IndGovtJobs',today)
            if row:yield row
    else:
        for a in BeautifulSoup(data,'html.parser').select('li a[href]'):
            name=' '.join(a.stripped_strings)
            url=a['href']
            if urlparse(url).hostname=='tinyurl.com':
                # Link to the source index instead of sending users through a shortener.
                url=SR+('latestjob/' if category=='Jobs' else 'admission/')+'#:~:text='+quote(name.split('|')[0].strip(),safe='')
            item=candidate(name,url,category,'Sarkari Result',today)
            if item:yield item

def verified():
    return [
      ('https://nitw.ac.in/media/media_library/2026/12/Advt._No._04_of_2026.pdf',
       'fe5671b80f41e30b6db1c9387923e1ce76b1069c1131ae4c2531006fdc75a5be',
       dict(name='NIT Warangal • Group A',site='NIT Warangal',title='Non-teaching recruitment and deputation • Advertisement 04/2026',level=3,
       opens='2026-12-17',close='2027-01-16',deadline='2027-01-16T23:59:00+05:30',apply='https://nitw.ac.in/Careers/',
       detail='Five positions in technical services, student activities and library services. Check the service and qualification rules for the specific post.')),
      ('https://uiic.co.in/web/sites/default/files/Recruitment_UiiC/Uiic-assistant-notification-2026.pdf',
       '047aa56781a0be6797148eb0dc37d71205c70f987749b117c22c2ef99eb463fe',
       dict(name='UIIC Assistant',site='UIIC',title='United India Insurance Company • Assistant recruitment',level=3,
       opens='2026-12-26',close='2027-01-14',pay='2027-01-14',apply='https://uiic.co.in/',exam='Preliminary test scheduled for 20 February 2027',
       detail='400 provisional vacancies. Check state-wise openings and the language requirement before submitting your application.'))]

def discover(result,old):
    today=date.fromisoformat(result['checked'][:10])
    by_url={i['url']:i for i in result['items']}
    indexes={'Jobs':SR+'latestjob/','Entrance':SR+'admission/','RSS':RSS}
    with ThreadPoolExecutor(4) as pool:
        futures={url:pool.submit(collect,url) for url in list(indexes.values())+[r[0] for r in verified()]}
        for category,url in indexes.items():
            key='IndGovtJobs' if category=='RSS' else 'Sarkari Result '+category
            try:
                rows=list(parse_index(futures[url].result(),category,today))
                result['boards'][key]=str(len(rows))+' listings'
            except Exception:
                result['boards'][key]='Unavailable'
                rows=[dict(i,status='Cached listing • check dates') for i in old.get('items',[]) if i.get('sourceType')=='publisher' and i['site']==key.split(' Jobs')[0].split(' Entrance')[0] and (category=='RSS' or category==i['category']) and i['reportedClose']>=today.isoformat()]
            for row in rows:
                if row['id'] not in result['results']:by_url.setdefault(row['url'],row)
        for url,digest,row in verified():
            try:
                if hashlib.sha256(futures[url].result()).hexdigest()!=digest:raise ValueError('Changed notice')
                if url not in result['results'] and today.isoformat()<=row['close']:
                    row.update(id=url,url=url,state='Central',category='Jobs',stage='Applications',status='One official record')
                    by_url[url]=row
                    result['boards'][row['site']]='Official notice checked'
            except Exception:result['boards'][row['site']]='Review required'
    result['items']=list(by_url.values())
    retain(result,old)

def retain(result,old):
    """Keep recently seen notices during source outages, never extend an application."""
    today=date.fromisoformat(result['checked'][:10])
    rows={}
    for row in result['items']:
        if irrelevant(row['title']):continue
        if row.get('status')!='Stale':row['seen']=today.isoformat()
        rows[row['url']]=row
    for row in old.get('items',[]):
        if row['url'] in rows or row.get('id') in result['results']:continue
        if result['boards'].get(row['site'])!='Unavailable' or irrelevant(row['title']):continue
        if row.get('close') or row.get('reportedClose') or row.get('stage')=='Applications':continue
        seen=row.get('seen',old.get('checked','')[:10])
        if seen and 0<=(today-date.fromisoformat(seen)).days<=3:
            rows[row['url']]=dict(row,seen=seen,status='Cached notice • last seen '+seen)
    result['items']=list(rows.values())
