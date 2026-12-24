"""Reviewed application records and exam-cycle lifecycle rules."""
import hashlib,re,json
from datetime import date,datetime,timedelta
from pathlib import Path
from bs4 import BeautifulSoup

SR='https://www.sarkariresult.com/'
BP='https://bpsc.bihar.gov.in/wp-content/uploads/BPSC_content/Notices/'
APPLY='https://bpsconline.bihar.gov.in/candidate/login'
JOB1=BP+'Advertisement-272026-Exploration-Excavation-Officer-Art-Culture-Dept_BPSC-20261207-1oeckq.pdf'
JOB2=BP+'AEDO-Advt-No.-16-2026_BPSC-20261126-d39c5b.pdf'
CUET='https://nta.ac.in/Download/Notice/Notice_20261221224400.pdf'
jobs=[
 dict(id='bpsc-16-2026',name='BPSC AEDO',title='Assistant Education Development Officer • 16/2026',level=3,
 url=JOB2,opens='2026-12-01',close='2026-12-31',pay='2026-12-30',secondary=SR+'2026/bpsc-aedo-16-2026/',
 digest='47f2b036513ffa9737d490ab6bbf2d20c12800246adf4a5490538c8b13c815ba',
 detail='935 posts • Pay level 5, starting at ₹29,200. A recognised bachelor’s degree or equivalent is required. Read pages 1 and 6 for qualifications and dates.'),
 dict(id='bpsc-27-2026',name='BPSC Archaeology',title='Exploration & Excavation Officer / Assistant Director (Conservation) / Conservation Officer • 27/2026',level=4,
 url=JOB1,opens='2026-12-23',close='2027-01-22',pay='2027-01-21',secondary=SR+'2026/bpsc-assistant-director-27-2026/',
 digest='4c26ceb942701604b7295fafcb9cd5d429f27cb1cc016bc871aa7ef0784e870c',
 detail='2 posts • Pay level 6, ₹35,400–1,12,400. A specified postgraduate degree in ancient history, archaeology or related studies is required, plus a qualifying diploma with at least 55% or three years of relevant experience. Read pages 1 and 4.')]
patterns=[
 ('CUET PG 2027',r'CUET\s*\(PG',3),('JEE Main 2027',r'JEE\s*\(Main',1),
 ('CSIR NET • Dec 2026','CSIR',4),('UGC NET • Dec 2026',r'UGC.?NET',4),
 ('NIFTEE 2027','NIFTEE',1),('CMAT 2027','CMAT',3),('SHRESHTA 2027','SHRESHTA',0),
 ('AISSEE 2027','AISSEE',0),('Army Cadet College 2027','Army Cadet',1),
 ('BPSC 72nd CCE','72nd Combined',3),('BPSC 71st CCE','71st Combined',3),
 ('BPSC Archaeology','Exploration',4)]
def identify(i):
    i['state']='Bihar' if i['site']=='BPSC' else 'Central'
    for name,pat,level in patterns:
        if re.search(pat,i['title'],re.I):
            i.update(name=name,level=level)
            break
    else:i.update(name=i['title'].split(':')[-1].strip()[:56],level=0)
    match=re.search(r'Advt\.\s*No\.\s*(\d+)/(\d{4})',i['title'],re.I)
    i['id']='bpsc-'+'-'.join(match.groups()) if match else (i['name'] if i['name'] in [p[0] for p in patterns] else i['url'])

def secondary_dates(raw):
    text=' '.join(BeautifulSoup(raw,'html.parser').stripped_strings)
    def find(p):
        m=re.search(p+r'\s*:?\s*(\d{1,2}\s*/\s*\d{1,2}\s*/\s*\d{4})',text,re.I)
        if not m:raise ValueError('Unrecognized secondary date')
        return datetime.strptime(re.sub(r'\s','',m.group(1)),'%d/%m/%Y').date().isoformat()
    return find('Application Begin'),find('Last Date for Apply Online'),find('(?:Pay Exam Fee|Fee Payment) Last Date')

def compare(i,raw):
    if secondary_dates(raw)!=(i['opens'],i['close'],i['pay']):
        i['status']='Review required'
        return False
    i['status']='Official dates match Sarkari Result'
    return True

def retire(result,today):
    # Only a confirmed final result counts. Preserve IDs after a notice leaves the feed.
    results=result['results']
    for i in result['items']:
        if i['stage']=='Result' and re.match(r'Final Results?\b',i['title'],re.I):
            m=re.search(r'_BPSC-(\d{8})-',i['url'])
            if m:results.setdefault(i['id'],datetime.strptime(m[1],'%Y%m%d').date().isoformat())
    results.update(json.loads(Path(__file__).with_name('results.json').read_text()))
    for i in result['items']:
        if i['id'] in results:i['resultDate']=results[i['id']]
    result['items']=[i for i in result['items'] if not i.get('resultDate') or today<date.fromisoformat(i['resultDate'])+timedelta(days=15)]

def enrich(result,old,fetch,issues):
    from concurrent.futures import ThreadPoolExecutor
    result['results']=old.get('results',{})
    for i in result['items']:identify(i)
    cuet=next((i for i in result['items'] if i['url']==CUET and i.get('deadline')),None)
    records=[]
    if cuet:
        cuet.update(close='2027-01-11',pay='2027-01-11',secondary=SR+'2027/nta-cuet-pg-2027/',apply='https://nta.gov.in/exams/cuet-pg/',exam='2 March 2027 onwards • 90 minutes per paper',eligibility='Check the degree and subject requirements of your chosen university. City information is scheduled for 10 February and admit cards for 23 February. Contact cuet-pg@nta.ac.in for help.')
        records.append(cuet)
    for j in jobs:
        i=dict(j,site='BPSC',category='Jobs',stage='Applications',state='Bihar',apply=APPLY,
               status='One official record',eligibility='Age on 1 August 2026 • 21–37 for unreserved men. Category and gender relaxations apply. ₹100 exam fee plus any applicable charges. Register on the BPSC portal, complete your profile, pay and save the submitted form.')
        records.append(i)
    existing={j['url'] for j in jobs}
    result['items']=[i for i in result['items'] if i['url'] not in existing]
    with ThreadPoolExecutor(4) as pool:
        pdfs={j['url']:pool.submit(fetch,j['url']) for j in jobs}
        pages={i['secondary']:pool.submit(fetch,i['secondary']) for i in records}
        healthy=True
        for i in records:
            if i['site']=='BPSC':
                try:
                    if hashlib.sha256(pdfs[i['url']].result()).hexdigest()!=i.pop('digest'):raise ValueError('Revised PDF')
                    if not result['health']['BPSC'] or any(j['id']==i['id'] and re.search('extension|postpon|revis|cancel|corrigendum',j['title'],re.I) for j in result['items']):raise ValueError('Review notices')
                except Exception as e:
                    issues.append(str(e))
                    continue
                result['items'].append(i)
            try:
                if not compare(i,pages[i['secondary']].result()):issues.append('Date mismatch '+i['id'])
            except Exception:
                healthy=False
                i['status']='Official only • secondary unavailable'
            if i['status']=='Review required':
                for key in ['close','deadline','pay','opens']:i.pop(key,None)
        result['health']['Sarkari Result']=result['checked'] if healthy else None
    retire(result,date.fromisoformat(result['checked'][:10]))
