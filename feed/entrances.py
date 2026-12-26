"""Review programme mappings separately from public exam-index discovery."""
import json
import re
from pathlib import Path
from bs4 import BeautifulSoup
from national import collect
from official import allowed

INDEXES={'Shiksha':'https://www.shiksha.com/',
         'Collegedunia':'https://collegedunia.com/exams',
         'AglaSem':'https://admission.aglasem.com/entrance-exams/'}
CATALOG=json.loads(Path(__file__).with_name('entrances.json').read_text(encoding='utf8'))

def index_names(raw):
    names=set()
    for link in BeautifulSoup(raw,'html.parser').select('a[href]'):
        title=' '.join(link.stripped_strings)
        title=re.sub(' college predictor$','',title,flags=re.I)
        title=re.sub(r'\s+20\d{2}.*$','',title)
        title={'NID DAT':'NID Entrance Exam','NCHM JEE':'NCHMCT JEE','AIIMS B.Sc Nursing':'AIIMS Nursing'}.get(title,title)
        if title in CATALOG['names']:
            names.add(title)
    return names

def append_entrances(result,fetch=collect):
    names=set()
    for site,url in INDEXES.items():
        try:
            found=index_names(fetch(url))
            if len(found)<5:
                raise ValueError('Incomplete index')
            status='Public index'
        except Exception:
            found=set(CATALOG['reviewed'][site])
            status='Reviewed index '+CATALOG['checked']
        result['boards'][site+' entrance index']=f'{status} • {len(found)} exams'
        names.update(found)
    for entry in CATALOG['programmes']:
        exam=entry['exam']
        # A rotating public index must not remove a saved guide.
        if not allowed(entry['url']):
            continue
        course=entry['course']
        name=exam+(' · '+course if course else '')
        key='study:'+name
        if key in result['results']:
            continue
        result['items'].append(dict(id=key,name=name,site=entry['site'],
            title=name+' • '+', '.join(entry['fields']),category='Entrance',
            state=entry['state'],fields=entry['fields'],level=entry['level'],
            url=entry['url'],stage='Exam guide',sourceType='guide',
            detail='Exam directory entry. Check the official site for subject requirements, age limits, course eligibility and current registration dates.',
            status='Directory listing'))

