"""Public recruitment notices. Publisher reports cannot establish an open window."""
from datetime import date, datetime, timedelta
from html import unescape
from urllib.parse import quote, urljoin, urlparse
import re
from bs4 import BeautifulSoup
from national import collect, IBPS

SSC = 'https://ssc.gov.in/home/notice-board'
RRB = 'https://www.rrbapply.gov.in/#/auth/landing'
ARMY = 'https://joinindianarmy.nic.in/'
SARKARI = 'https://www.sarkariexam.com/'
TRACKER = 'https://www.govexamtracker.com/'
PORTALS = {'SSC': SSC, 'Railway RRB': RRB, 'IBPS': IBPS, 'Indian Army': ARMY}


def clean(node):
    return ' '.join(unescape(node.get_text(' ', strip=True)).split())


def recent(value, today, days=15):
    try:
        posted = datetime.strptime(value, '%d %b %Y').date()
        return today - timedelta(days=days) <= posted <= today
    except ValueError:
        return False


def notice(site, title, url, publisher=None):
    row = dict(id=url, url=url, name=site+' • '+title[:70], title=title,
               site=publisher or site, category='Jobs', state='Central', level=0,
               stage='Notice', status='Official notice • Check dates on the portal')
    if publisher:
        row.update(sourceType='publisher', stage='Check dates', sources=[PORTALS[site]],
                   status='Publisher report only. Check the official portal before applying.',
                   detail='The supporting source opens the organising body’s portal. Application dates have not been verified.')
    return row


def dynamic(site, html, today):
    soup = BeautifulSoup(html, 'html.parser')
    if site == 'SSC':
        for node in soup.select('.flx')[:25]:
            title = node.select_one('.rightSection p.text')
            parts = [clean(x) for x in node.select('.dateBox .year, .dateBox .date')]
            if not title or len(parts) != 3:
                continue
            stamp = ' '.join([parts[1], parts[0], parts[2]])
            if recent(stamp, today):
                text = clean(title)
                yield notice(site, stamp+' • '+text, SSC+'#:~:text='+quote(text[:80], safe=''))
    elif 'currently no advertisement is live' not in clean(soup).lower():
        for node in soup.select('.notice-item'):
            dates = [clean(x) for x in node.select('.new-date')]
            if len(dates) != 2 or 'CEN' not in clean(node):
                continue
            try:
                start, end = [datetime.strptime(s.split()[0], '%d.%m.%Y').date() for s in dates]
            except ValueError:
                continue
            if start <= end and today <= end <= today+timedelta(days=150):
                title = clean(node).strip('🔔 ')
                row = notice(site, title, RRB.replace('#','?notice='+quote(title[:70], safe='')+'#'))
                row.update(sources=[RRB], status='RRB update • Confirm application status and times on the portal')
                yield row


def render(site):
    from playwright.sync_api import sync_playwright
    with sync_playwright() as engine:
        with engine.chromium.launch(channel='chrome',headless=True) as browser:
            page = browser.new_page()
            url = PORTALS[site]
            page.goto(url, wait_until='domcontentloaded', timeout=30000)
            selector = '.flx .rightSection p.text' if site=='SSC' else '.notice-item, .whats_new li'
            page.wait_for_selector(selector, timeout=15000)
            if urlparse(page.url).netloc != urlparse(url).netloc or not page.url.startswith('https://'):
                raise ValueError('Unexpected redirect')
            return page.content()


def ibps(today):
    root = BeautifulSoup(collect(IBPS), 'html.parser')
    links = {a['href'] for a in root.select('a[href]') if re.fullmatch(
        re.escape(IBPS)+r'index.php/(management-trainees|specialist-officers|clerical-cadre|regional-rural-bank)-[ivxl]+/', a['href'])}
    for link in sorted(links)[:6]:
        try:
            page = BeautifulSoup(collect(link), 'html.parser')
        except (OSError, ValueError):
            continue
        for a in page.select('a[href]'):
            stamp = a.select_one('.detail-first-heading')
            title = a.select_one('.detail-second-heading')
            if not stamp or not title or not recent(clean(stamp), today):
                continue
            if a['href'].startswith(IBPS+'wp-content/uploads/') and a['href'].lower().endswith('.pdf'):
                yield notice('IBPS', clean(title), a['href'])


def authority(title):
    for pattern, site in [(r'Indian Army|Agniveer Army|Army Agniveer|Zonal Recruitment Office','Indian Army'),
                          (r'IBPS|CRP[- ](?:CSA|PO|SPL|RRB)','IBPS'),
                          (r'Railway|RRB|RRC','Railway RRB'),
                          (r'SSC (?:CGL|CHSL|GD|MTS|JHT|CPO|JE|Steno\w*)|Staff Selection Commission','SSC')]:
        if re.search(r'\b(?:'+pattern+r')\b',title,re.I):
            return site


def reports(html, today, sector=None):
    base = TRACKER if sector else SARKARI
    for a in BeautifulSoup(html,'html.parser').select('a[href]'):
        url = urljoin(base, a['href'])
        if not url.startswith(base) or not urlparse(url).path.strip('/'):
            continue
        title = clean(a)
        if not 14 <= len(title) <= 320 or re.search(r'video|final result|syllabus|answer key|cut.?off',title,re.I):
            continue
        site = authority(title)
        if sector:
            if not url.startswith(base+'jobs/') or not a.parent.name == 'li':
                continue
            if sector=='ssc' and not site and re.search(r'Havaldar|Stenographer|Constable.*Delhi Police|Combined Graduate Level',title,re.I):
                site='SSC'
            if sector=='defence' and title=='Eligibility Criteria for Agniveer Recruitment':
                site='Indian Army'
            if not site:
                continue
            match = re.search(r'\(([^()]*?)(\d{1,2} [A-Za-z]{3} 20\d\d)\)$',clean(a.parent))
            if not match:
                continue
            row = notice(site,title,url,'GovExamTracker')
            if match[1].strip().lower()=='last date':
                try:
                    end = datetime.strptime(match[2],'%d %b %Y').date()
                except ValueError:
                    continue
                if not today <= end <= today+timedelta(days=150):
                    continue
                row['reportedClose']=end.isoformat()
            elif not recent(match[2],today):
                continue
            yield row
        elif site and re.search(r'\b(?:online form|offline form|admit card|exam city|recruitment|application status)\b',title,re.I):
            if re.search(r'\b(?:'+str(today.year)+'|'+str(today.year+1)+r')\b',title):
                yield notice(site,title,url,'SarkariExam')


def append_central(result):
    today = date.fromisoformat(result['checked'][:10])
    existing = {i['url'] for i in result['items']}
    def add(key, read):
        count = 0
        try:
            for row in read():
                if row['url'] in existing or row['id'] in result['results']:
                    continue
                existing.add(row['url'])
                result['items'].append(row)
                count += 1
                if count >= 20:
                    break
            result['boards'][key] = str(count)+' new notices'
        except Exception as error:
            result['boards'][key] = 'Unavailable'
            print(key,type(error).__name__)
    for site in ('SSC','Railway RRB'):
        add(site, lambda: dynamic(site,render(site),today))
    add('IBPS recruitment pages',lambda: ibps(today))
    add('SarkariExam',lambda: reports(collect(SARKARI),today))
    for sector in ('railway','ssc','banking','defence'):
        add('GovExamTracker '+sector,lambda: reports(collect(TRACKER+'category/'+sector),today,sector))

def supplement(result, snapshot):
    """Add recent official links checked outside the runner, without renewing their age."""
    seen = date.fromisoformat(snapshot['seen'])
    today = date.fromisoformat(result['checked'][:10])
    if not 0 <= (today-seen).days <= 3:
        return
    known = {i['url'] for i in result['items']}
    for entry in snapshot['items']:
        site, url = entry['site'], entry['url']
        if site=='SSC' and url.startswith(SSC+'#:~:text='):
            key='SSC'
        elif site=='IBPS' and url.startswith(IBPS+'wp-content/uploads/') and url.lower().endswith('.pdf'):
            key='IBPS recruitment pages'
        else:
            continue
        if result['boards'].get(key) not in ('Unavailable','0 new notices'):
            continue
        if url in known or url in result['results']:
            continue
        row = notice(site,entry['title'],url)
        row.update(status='Cached official notice • last checked '+str(seen),seen=str(seen))
        result['items'].append(row)
        known.add(url)
