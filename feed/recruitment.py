"""Additional authority notices. Directory entries are never open applications."""
import hashlib,json,re
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from urllib.parse import urljoin,urlparse
from bs4 import BeautifulSoup
from national import collect,DIRECTORY,notice_years
from official import allowed

COURT={
 '145':('District courts · English Stenographer II','21','f9534243a22992ca4820f6758563d5af55b738109e6cc39aef75368a8f4de94e'),
 '248':('High Court · English Stenographer II','14','20f87ecf7153e50f8cfa6b64c31c49de61317e8549193ef06335cd1e55a12ac3'),
 '392':('High Court · Translator','07','370987a71e67dffdee88fdc399f3448f0ff3bb7f1e0e01f468fbb79c3bf6b5f6'),
 '496_1':('District courts · Gujarati Stenographer II','28','a0fe488dbfa17d1b864a56e4f0466d5f5c2134d26a058ea3d808577b0462ea13')}
def sector(b):
    if b['kind']=='Public service' and b['state']!='Central':return 'State PCS'
    if 'Staff selection' in b['tags'] and b['state']!='Central':return 'Staff selection'
    if b['kind'] in ('Judiciary','Central PSU','State PSU'):return b['kind']

def notices(b,raw,today):
    base=b['url']
    soup=BeautifulSoup(raw,'html.parser')
    out={}
    eligible=notice_years(today)
    for a in soup.select('a[href]'):
        link=a['href'].strip().replace('\\','/').replace(' ','%20')
        if not link:continue
        url=urljoin(base,link)
        if not allowed(url) or urlparse(url).hostname!=urlparse(base).hostname:continue
        path=urlparse(url).path
        if not path.lower().endswith('.pdf'):continue
        title=' '.join(a.stripped_strings)
        if len(title)<18:
            parent=a.find_parent('tr')
            if parent:title=' '.join(parent.stripped_strings)
        if len(title)<18 and '/uploads/career/' in path:title=path.split('/')[-1][:-4].replace('-',' ')
        title=' '.join(title.split())
        if re.search(r'holiday|portal unavailable|promotion to|^order\b|^Hindi Advertisement$|^Detailed Advertisement$|^brief advertisement|unauthorised circulation',title,re.I):continue
        if b['name']=='Gujarat High Court' and re.match('Detailed Advertisement for the Posts of (Gujarati Stenographer|English Stenographer|Translator)',title,re.I):continue
        if not 10<len(title)<650 or not re.search(r'recruit|vacanc|advt|advertis|exam schedule|trainee|civil judge|judicial service|district judge|stenograph|apprentice|engagement of|document verification|notice for DV|staff selection|ભરતી|જાહેરાત',title,re.I):continue
        if not any(y in title+path for y in eligible):continue
        row=dict(site=b['name'],state=b['state'],id=url,url=url,title=title[:430],name=title[:85],level=0,stage='Notice',category='Jobs',sector=sector(b),sourceType='authority',status='Official document • Check eligibility and dates')
        if 'civil judge' in title.lower() or 'judicial service' in title.lower():row.update(level=3,sector='Judiciary',eligibility='Check law degree, practice and other conditions in the notice.')
        if b['name']=='Gujarat High Court OJAS':
            match=re.search(r'999_999_2026_12_21_(\d+(?:_1)?)\.pdf$',path)
            if match and match[1] in COURT:
                name,day,digest=COURT[match[1]]
                row.update(name=name,site='Gujarat High Court')
                try:
                    if hashlib.sha256(collect(url)).hexdigest()==digest and not re.search('extension|corrigendum|postpon|cancel',soup.get_text(),re.I):
                        row.update(level=3,opens='2026-12-28',opensAt='2026-12-28T12:00:00+05:30',close='2027-01-20',deadline='2027-01-20T23:59:00+05:30',stage='Applications',apply=base,detail='Applications open at noon IST. Tentative elimination test on '+day+' February 2027. Check the advertisement for subsequent skill or translation tests.',eligibility='Graduate. Check computer knowledge, languages and post-specific skills in the advertisement.')
                except Exception:pass
        if b['name']=='ECIL':
            m=re.match(r'\d+\s+(\S+/20\d\d)\s+',title)
            if m:row.update(id='ECIL-'+m[1],name=title[m.end():][:82])
        if b['name']=='Gujarat High Court OJAS':
            m=re.search(r'RC/(\d+/20\d\d)\s*[- ]*\((\w+)\)',title)
            if m:row['id']='GHC-'+m[1]+'-'+m[2]
        out[url]=row
        if len(out)>=10:break
    return list(out.values())

def extend(result,old):
    boards=json.loads(DIRECTORY.read_text(encoding='utf8'))
    sources={b['url']:b for b in boards if sector(b) and (sector(b)!='State PCS' or b['state']=='Gujarat')}
    def read(b):
        try:return notices(b,collect(b['url']),date.fromisoformat(result['checked'][:10]))
        except Exception:return None
    seen={i['url'] for i in result['items'] if i.get('sourceType')!='publisher'}
    with ThreadPoolExecutor(8) as pool:
        for b,rows in zip(sources.values(),pool.map(read,sources.values())):
            result['boards'][b['name']]='Unavailable' if rows is None else ('Notices found' if rows else 'No matching notices')
            if rows is None:
                rows=[dict(i,status='Stale',stage='Notice') for i in old.get('items',[]) if i.get('sourceType')=='authority' and i.get('origin')==b['url'] and (result['checked'][:10]==i.get('seen') or i.get('close','')>=result['checked'][:10])]
            for row in rows:
                if row['url'] in seen or row['id'] in result['results']:continue
                seen.add(row['url'])
                row.update(origin=b['url'])
                row.setdefault('seen',result['checked'][:10])
                result['items'].append(row)
    reconcile_gujarat(result)
    seen.update(i['url'] for i in result['items'])
    result['items']=[i for i in result['items'] if not (i.get('sourceType')=='publisher' and 'Gujarat High Court Stenographer' in i['name'] and len([l for l in i.get('officialLinks',[]) if l['url'] in seen])>=4)]
    for i in result['items']:
        if i['category']!='Jobs':continue
        text=i['name']+' '+i['title']
        if re.search(r'\bcivil judge|judicial service|district judge|\bHJS\b',text,re.I):
            i['sector']='Judiciary'
            if not i.get('level'):i['level']=3
        elif 'High Court' in i['site'] or 'High Court' in text:i['sector']='Judiciary'
        elif i['site']=='Punjab State Power Corporation':i['sector']='State PSU'
        elif i['site'].endswith(' PSC') or i['site']=='BPSC':i['sector']='State PCS'
        if i.get('sector') and i['sector']!='State PCS':continue
        for b in sources.values():
            if sector(b) not in ('Central PSU','State PSU','Staff selection'):continue
            key=b['name'].split()[0] if sector(b)=='Central PSU' else b['name'].split()[-1]
            if len(key)<3 or not key.isupper() or not re.match(re.escape(key)+r'\b',i['name'],re.I):continue
            if key=='NTPC' and re.search('RRB|Railway',text,re.I):continue
            i.update(sector=sector(b),state=b['state'])
            if i.get('sourceType')=='publisher' and not i.get('officialLinks'):i['officialLinks']=[dict(url=b['url'],kind='Official site')]
            break

def reconcile_gujarat(result):
    # Compare the advertisement file on both official hosts. Never infer an
    # open window when the portal reader could not verify the current document.
    rows=result['items']
    today=result['checked'][:10]
    fallback=json.loads(DIRECTORY.parents[1].joinpath('feed/gujarat.json').read_text(encoding='utf8'))
    for entry in fallback:
        if today>'2027-02-23' or entry['id'] in result.get('results',{}):continue
        filename=entry['url'].rsplit('/',1)[1]
        if entry.get('opens'):
            copies=[i for i in rows if i['site']=='Gujarat High Court' and i['url'].endswith('/'+filename)]
            current=next((i for i in copies if i.get('level')==3 and i.get('stage')=='Applications'),None)
            rows[:]=[i for i in rows if i not in copies]
            match=re.search(r'RC/(\d+/20\d\d)\s*[- ]*\((\w+)\)',entry['title'])
            if match:entry['id']='GHC-'+match[1]+'-'+match[2]
            if current:
                rows.append(current)
                continue
            entry.update(stage='Upcoming' if today<entry['opens'] else 'Check dates',
                         status='Reviewed advertisement • 26 December 2026. Check for changes on the official portal.')
            entry['detail']='Advertised window 28 December 2026 to 20 January 2027. '+entry['detail']
            if today>entry['close']:entry['stage']='Closed'
        else:
            if any(i['url']==entry['url'] for i in rows):continue
            entry.update(status='Cached official notice • 26 December 2026')
        rows.append(entry)
    rows[:]=[i for i in rows if not (i['site']=='Gujarat High Court' and
        (i['url'].endswith('/999_999_2026_12_18_420.pdf') or 'HIGH COURT OF JHARKHAND' in i['title'].upper()))]
    for i in rows:
        if i['name'] in ('NHPC Trainee Engineers','NHPC Trainee Engineer') and i.get('reportedClose')=='2026-12-26':
            i['examKey']='NHPC:Trainee Engineer:2026-12-26'
