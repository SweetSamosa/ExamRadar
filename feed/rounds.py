"""Reviewed cycle milestones and recruitment information."""
import re,json
from pathlib import Path
SSC='https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/'
CAL='https://www.upsc.gov.in/examination-calendar/'
SCHEDULE='https://ssc.gov.in/home/notice-board'
def enrich_rounds(data):
    rows=data['items']
    date=data['checked'][:10]
    def add(code,year,title,level,url,rounds,detail,pattern,until):
        if date>until:return
        key=code+'-'+year
        if key in data.get('results',{}):return
        site='UPSC' if code=='CSE' else 'SSC'
        matches=[]
        for row in rows:
            text=row['title']
            if row['category']!='Jobs' or row['state']!='Central' or not re.search(pattern,text,re.I):continue
            if not re.search(r'\b'+year+r'\b',text):continue
            if row['site']!=site and not row['name'].startswith(site+' '):continue
            matches.append(row)
        notes=[]
        for row in matches:
            if row.get('sourceType')=='publisher':
                for item in row.get('officialLinks',[]):
                    if item['kind']=='Document' and item['url'].startswith(SSC):
                        notes.append(dict(title='SSC document · '+item['url'].split('/')[-1],url=item['url'],stage='Document'))
            else:notes.append(dict(title=row['title'],url=row['url'],stage=row['stage']))
            rows.remove(row)
        if code=='CHSL':
            notes.insert(0,dict(title='Tier I · Examination city and admission certificate, 23 November 2026',url=SSC+'notice_23112026.pdf',stage='Schedule'))
        notes.append(dict(title=title+' · '+year,url=url,stage='Notice'))
        rows.append(dict(id=key,examKey=key,name=site+' '+code+' '+year,site=site,title=title,category='Jobs',level=level,
            state='Central',sourceType='cycle',url=url,stage='Exam cycle',detail=detail,rounds=rounds,
            status='Official schedule · Check for revisions',sources=[CAL if site=='UPSC' else SCHEDULE],notices=notes))
    add('CHSL','2026','Combined Higher Secondary (10+2) Level Examination',2,SSC+'Notice_of_adv_chsl_2026.pdf',
        [['Tier I','3–31 Dec 2026'],['Tier II','Date pending']],
        'Tier II includes the skill or typing test for the relevant post. Follow SSC for the schedule. The November city notice revises the earlier Tier I calendar.',
        r'\bCHSL\b|Combined Higher Secondary','2027-12-31')
    add('CGL','2026','Combined Graduate Level Examination',3,SSC+'Notice_of_adv_cgl_2026.pdf',
        [['Tier I','Computer based'],['Tier II','Check schedule']],
        'Tier II includes Paper I for all posts and additional papers for specified posts. Confirm dates in the latest SSC notice.',
        r'\bCGL\b|Combined Graduate Level','2027-12-31')
    add('CSE','2027','Civil Services Examination · IAS, IPS and other services',3,CAL,
        [['Prelims','23 May 2027'],['Mains','20 Aug 2027*'],['Interview','Date pending']],
        'Notification planned for 13 January 2027. *Mains start is provisional. Check the annual calendar and the latest UPSC notification. The personality test follows the written mains.',
        r'Civil Services|\bCSE\b','2028-09-30')
    boards=json.loads(Path(__file__).parents[1].joinpath('web/boards.json').read_text(encoding='utf8'))
    psus=[b for b in boards if b['kind'].endswith('PSU')]
    for i in rows:
        if i['category']!='Jobs':continue
        if i.get('sourceType')=='publisher':
            for b in psus:
                tokens=[v for v in b['name'].split() if v.isupper() and len(v)>=3]+[b['name'].split()[0]]
                if not any(re.search(r'\b'+re.escape(v)+r'\b',i['name'],re.I) for v in tokens if len(v)>=3 and v not in ('Bihar','Gujarat','National','India','Indian','State','Punjab','Power','Tamil','Kerala','Uttar','Bharat','Rail','Oil','Garden','Engineers','Madras','Nuclear','Mishra','Singareni','Coal')):continue
                if re.search(r'Railway|RRB',i['name'],re.I):continue
                i.update(sector=b['kind'],state=b['state'],employer=b['name'],origin=b['url'])
                links=i.setdefault('officialLinks',[])
                if not any(v['url']==b['url'] for v in links):links.append({'url':b['url'],'kind':'Official site'})
                break
        if not i.get('sector','').endswith('PSU'):continue
        m=re.search(r'\b([\d,]+)\s+(?:posts?|vacanc(?:y|ies)|positions?)\b',i['title'],re.I)
        if m and i.get('sourceType')=='publisher':i['reportedPosts']=m[1]
        if i['site']=='ECIL' and i['id'] in ['ECIL-13/2026','ECIL-14/2026'] and i['url'].endswith(('Advt_13_2026.pdf','Advt_14_2026.pdf')):
            gm=i['id']=='ECIL-14/2026'
            i.update(name='ECIL • '+('General Managers · 14/2026' if gm else 'Executive recruitment · 13/2026'),level=3,
                employer='Electronics Corporation of India Limited',stage='Check dates',
                detail=('7 backlog posts across HR, Finance and Technical. Pay scale ₹1,20,000–2,80,000. 24 years of post-qualification experience. UR upper age limit 55.' if gm else
                'HR, Finance, Company Secretary, Law and other executive posts. Experience and age limits vary by grade. See the post table on page 1.')+
                ' Online applications from 19 December 2026 at 2 PM IST. Signed hard copy and supporting documents must reach ECIL by 15 January 2027 at 2 PM IST.',
                close='2027-01-08',deadline='2027-01-08T14:00:00+05:30',opens='2026-12-19',apply='https://www.ecil.co.in/jobs.html',
                eligibility='Experienced applicants only. Check section 2.1 for the required degree, discipline and service history. Interview dates will be communicated separately.')
