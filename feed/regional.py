"""State and UT portals with separate notice and application formats."""
from concurrent.futures import ThreadPoolExecutor
from datetime import date,datetime
from urllib.parse import urljoin,urlparse
import re,hashlib
from bs4 import BeautifulSoup
from national import collect

TABLES={
 'DNH and DD recruitment':('Dadra and Nagar Haveli and Daman and Diu','https://ddd.gov.in/notice-category/recruitments/'),
 'Lakshadweep Administration':('Lakshadweep','https://lakshadweep.gov.in/notice_category/recruitment/'),
 'Kargil recruitment':('Ladakh','https://kargil.nic.in/notice_category/recruitment/'),
 'Kalimpong recruitment':('West Bengal','https://kalimpong.gov.in/notice_category/recruitment/')}
LINKS={
 'WBJEE':('West Bengal','https://wbjeeb.nic.in/wbjee/',r'counselling notification|information bulletin'),
 'Punjab State Power Corporation':('Punjab','https://www.pspcl.in/Recruitment',r'recruitment.*2026'),
 'Rajasthan High Court':('Rajasthan','https://hcraj.nic.in/hcraj/recruitment.php',r'2026$'),
 'Mizoram PSC notices':('Mizoram','https://mpsc.mizoram.gov.in/',r'answer key|notification.*download|examination'),
 'Nagaland Police':('Nagaland','https://police.nagaland.gov.in/recents-news/',r'recruitment.*2026'),
 'Puducherry Administration':('Puducherry','https://py.gov.in/recruitment',r'application|recruitment|vacanc|notification'),
 'Nicobar Forest Division':('Andaman and Nicobar Islands','https://erecruitment.andamannicobar.gov.in/',r'mazdoor.*start date')}
LAD='https://cdn.s3waas.gov.in/s341ae36ecb9b3eee609d05b90c14222fb/uploads/2026/12/'
LADAKH={
 LAD+'17980110256783.pdf':('72620bc632f604dea03bb2a46ef0e4aca7278c54b032b99d95ad75fa4e534f59','10+2',2,'2026-12-23'),
 LAD+'17978461634467.pdf':('41b5974b078eff8d15837b71b6f1ff0c16328dbfe55b5599ebcb34a9a235c873','Graduate and above',3,'2026-12-22')}

def parse(site,raw,today):
    soup=BeautifulSoup(raw,'html.parser')
    def check(a):
        return ' '.join(a.get_text(' ',strip=True).split())
    if site in TABLES:
        state,base=TABLES[site]
        for r in soup.select('tr'):
            cells=r.select('td')
            if len(cells)<5:continue
            a=cells[-1].select_one('a[href]')
            if not a:continue
            try:end=datetime.strptime(check(cells[-2]),'%d/%m/%Y').date()
            except ValueError:continue
            if end<today:continue
            title=check(cells[-5])
            if not re.search('application|advertisement|vacanc|recruit|engagement|interview',title,re.I) or re.search('engagement order',title,re.I):continue
            yield state,base,title,a['href']
    else:
        state,base,pattern=LINKS[site]
        for a in soup.select('a[href]'):
            href=a['href']
            title=check(a)
            if site=='Puducherry Administration':
                parent=a.find_parent('li',class_='views-row')
                if not parent or not re.search('202[67].*pdf',href,re.I):continue
                title=check(parent)
            if not re.search(pattern,title,re.I):continue
            if site=='Rajasthan High Court' and 'recruitment_detail' not in href:continue
            if site=='Mizoram PSC notices' and '/post/' not in href:continue
            if site=='WBJEE' and '.pdf' not in href.lower():continue
            yield state,base,title,href

def rows(site,raw,today):
    out={}
    for state,base,title,link in parse(site,raw,today):
        url=urljoin(base,link)
        p=urlparse(url)
        if p.scheme!='https' or p.hostname not in {urlparse(base).hostname,'cdnbbsr.s3waas.gov.in','cdn.s3waas.gov.in'} or p.username:continue
        item=dict(id=url,url=url,title=title[:440],name=title[:72],stage='Notice',state=state,site=site,
                  sourceType='regional',level=0,category='Entrance' if site=='WBJEE' else 'Jobs',
                  status='Official notice • Confirm the latest dates with the authority.')
        if url in LADAKH:
            digest,label,level,opening=LADAKH[url]
            if hashlib.sha256(collect(url)).hexdigest()==digest:
                item.update(name='LSSSSB • '+label,opens=opening,close='2027-01-22',pay='2027-01-23',deadline='2027-01-22T18:00:00+05:30',
                    apply='https://lssssb.ladakh.gov.in/',detail='Application closes at 6 PM IST. Payment closes the next day at 6 PM IST. Check the domicile, subject and experience conditions for each post. Tablet-based exam date to follow.',
                    status='Official advertisement • Page 1',stage='Applications',level=level)
        if site=='Nicobar Forest Division' and '26-12-2026' in title and hashlib.sha256(collect(url)).hexdigest()=='1a35808950ddd7939d7e016b10a367478b9e5997f1bb987fba33eea929a1dc81':
            item.update(name='Nicobar Forest Division • Mazdoor',opens='2026-11-26',close='2026-12-26',pay='2026-12-26',
                deadline='2026-12-26T23:59:00+05:30',apply=base,detail='Group C industrial post. Check the physical requirements and eligibility in the vacancy notice. The physical test schedule will be announced separately.',
                status='Official portal and advertisement • Page 1',stage='Applications')
        out[url]=item
        if len(out)>=8:break
    return list(out.values())

def add_regional(result):
    today=date.fromisoformat(result['checked'][:10])
    def load(site):
        try:
            args=TABLES.get(site) or LINKS[site]
            try:raw=collect(args[1])
            except Exception:
                if site!='Nagaland Police':raise
                raw=collect(args[1])
            return site,rows(site,raw,today)
        except Exception:return site,None
    with ThreadPoolExecutor(max_workers=5) as pool:
        for site,items in pool.map(load,[*TABLES,*LINKS]):
            result['boards'][site]='Unavailable' if items is None else ('Notices found' if items else 'No matching notices')
            result['items'].extend(r for r in items or [] if r['id'] not in result['results'])
