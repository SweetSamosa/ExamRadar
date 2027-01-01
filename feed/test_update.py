import unittest
from update import parse,reconcile
from discovery import candidate,retain
from regional import rows
import gzip,json
from national import parse_board,decode,DIRECTORY
from datetime import date
from catalog import compare,retire,identify

from central import reports, dynamic, authority

class Checks(unittest.TestCase):
    def test_guide_sources(self):
        from guide_updates import extract
        page='<title>Board</title><a href="/fix.pdf">Correction in UGCET 2027 application form</a><a href="/pg.pdf">PGCET 2027 admit card</a><a href="https://example.com/x">UGCET result 2027</a>'
        rows=extract('https://cetonline.karnataka.gov.in/',page,'KCET',2,2026)
        self.assertEqual([r['stage'] for r in rows],['Correction'])
        self.assertEqual(rows[0]['url'],'https://cetonline.karnataka.gov.in/fix.pdf')
        self.assertEqual(extract('https://cetonline.karnataka.gov.in/',page,'Karnataka PGCET',3,2026)[0]['stage'],'Admit card')


    def test_entrance_index(self):
        from entrances import index_names,append_entrances
        self.assertEqual(index_names('<a href="/a">NEET UG</a><a href="/b">KCET College predictor</a>'),{'NEET UG','KCET'})
        result=dict(items=[],boards={},results={})
        append_entrances(result,lambda _: b'<html></html>')
        rows=result['items']
        self.assertEqual(len(rows),49)
        self.assertEqual(len({i['id'] for i in rows}),len(rows))
        self.assertTrue(all(i['fields'] and 'close' not in i and 'shiksha' not in i['url'] for i in rows))
        self.assertEqual({i['level'] for i in rows if 'CLAT' in i['name']},{2,3})

    def test_authority_links(self):
        from official import extract,allowed
        body='<a href="https://ssc.gov.in/a.pdf">Details</a><a href="https://ssc.gov.in/">Official website</a>'
        page=body+body+'<a href="https://example.org/c.pdf">Download</a>'
        self.assertEqual([i['kind'] for i in extract(page,'https://www.sarkariexam.com/')],['Document','Official site'])
        for url in ['https://ssc.gov.in.example.org/a.pdf','https://user@ssc.gov.in/a.pdf','https://ssc.gov.in/redirect?url=https://example.org','http://ssc.gov.in/']:
            self.assertFalse(allowed(url))

    def test_official_cache(self):
        from central import supplement, SSC
        entry=dict(site='SSC',title='Notice',url=SSC+'#:~:text=Notice')
        saved=dict(seen='2026-12-25',items=[entry,entry,dict(entry,url='https://example.org/')])
        for day,count in [(25,1),(28,1),(29,0)]:
            result=dict(checked='2026-12-'+str(day),boards={'SSC':'Unavailable'},items=[],results={})
            supplement(result,saved)
            self.assertEqual(len(result['items']),count)
            if count:
                self.assertEqual(result['items'][0]['seen'],saved['seen'])
                self.assertNotIn('close',result['items'][0])

    def test_portal_dates(self):
        page = '<div class="flx"><div class="dateBox"><span class="year">Dec</span><span class="date">22</span><span class="year">2026</span></div><div class="rightSection"><p class="text">GD notice</p></div></div>'
        self.assertEqual(len(list(dynamic('SSC',page,date(2026,12,25)))),1)
        self.assertFalse(list(dynamic('SSC',page,date(2027,1,12))))
        page = '<span class="notice-item">CEN 01 <span class="new-date">01.12.2026</span><span class="new-date">31.12.2026</span></span>'
        self.assertFalse(list(dynamic('Railway RRB',page+'Currently no advertisement is live',date(2026,12,25))))
        self.assertFalse(list(dynamic('Railway RRB',page,date(2027,1,1))))
        self.assertNotIn('close',next(dynamic('Railway RRB',page,date(2026,12,25))))

    def test_publishers(self):
        today=date(2026,12,25)
        page='<li><a href="/jobs/1">IBPS RRB applications</a> (last date 28 Dec 2026)</li>'
        row=next(reports(page,today,'banking'))
        self.assertEqual(row['reportedClose'],'2026-12-28')
        self.assertTrue(row['name'].startswith('IBPS'))
        self.assertNotIn('close',row)
        self.assertFalse(list(reports(page,date(2026,12,29),'banking')))
        self.assertFalse(list(reports(page.replace('/jobs/','https://example.org/jobs/'),today,'banking')))
        item=next(reports('<a href="/rrb/">Railway RRB Group D Online Form 2027</a>',today))
        self.assertEqual(item['sourceType'],'publisher')
        self.assertNotIn('opens',item)
        self.assertEqual(authority('Indian Army SSC Technical'),'Indian Army')
        self.assertIsNone(authority('Indian Navy SSC Officer'))

    def test_district_listing_deadline_is_not_application_deadline(self):
        page='<table><tr><td>Recruitment notification</td><td>Details</td><td>22/12/2026</td><td>23/01/2027</td><td><a href="https://cdn.s3waas.gov.in/test.pdf">PDF</a></td></tr></table>'
        item=rows('Kargil recruitment',page,date(2026,12,25))[0]
        self.assertEqual(item['state'],'Ladakh')
        self.assertNotIn('close',item)
        self.assertEqual(rows('Kargil recruitment',page,date(2027,1,24)),[])

    def test_state_link(self):
        page='<a href="/recruitment_detail.php?id=123">Junior Accountant, 2026</a>'
        item=rows('Rajasthan High Court',page,date(2026,12,25))[0]
        self.assertEqual(item['state'],'Rajasthan')
        self.assertEqual(item['stage'],'Notice')

    def test_publisher_dates_never_become_live(self):
        title='HPRCA Clerk Online Form | Last Date : 15/01/2027'
        row=candidate(title,'https://www.sarkariresult.com/2026/hprca/','Jobs','Sarkari Result',date(2026,12,25))
        self.assertEqual(row['state'],'Himachal Pradesh')
        self.assertNotIn('close',row)
        self.assertEqual(row['reportedClose'],'2027-01-15')
        self.assertIsNone(candidate(title,'https://tinyurl.com/example','Jobs','Sarkari Result',date(2026,12,25)))

    def test_outage_only_keeps_recent_notices(self):
        now={'items':[],'boards':{'HPSC':'Unavailable'},'results':{},'checked':'2026-12-25'}
        old={'items':[dict(site='HPSC',title='Exam notice',url='a'),dict(site='HPSC',title='Exam notice',url='b',close='2026-12-31')],'checked':'2026-12-23'}
        retain(now,old)
        self.assertEqual([r['url'] for r in now['items']],['a'])
        self.assertIn('Cached',now['items'][0]['status'])
    def test_directory(self):
        boards=json.loads(DIRECTORY.read_text(encoding="utf8"))
        self.assertEqual(len({r['state'] for r in boards}-{'Central'}),36)
        self.assertEqual(sum(r['kind']=='Public service' for r in boards),29)
        self.assertEqual(len(boards),len({(r['state'],r['url']) for r in boards}))
        self.assertTrue(all(r['url'].startswith('https://') for r in boards))

        for u in {r['url'] for r in boards}:
            shared=[b for b in boards if b['url']==u]
            if len(shared)>1:self.assertTrue(all(b['kind']=='Judiciary' for b in shared))
        self.assertEqual(len({r['state'] for r in boards if r['kind']=='Judiciary'}-{'Central'}),36)

    def test_recruitment(self):
        from recruitment import notices
        b=dict(name='GSECL',state='Gujarat',kind='State PSU',tags='',url='https://www.gsecl.in/career/')
        html='<a href="/jobs2026.pdf">Recruitment of Trainee Engineers</a>'
        rows=notices(b,html+html.replace('/jobs','https://example.org/jobs'),date(2026,12,31))
        self.assertEqual(len(rows),1)
        self.assertEqual(rows[0]['stage'],'Notice')
        self.assertEqual(rows[0]['sector'],'State PSU')

    def test_recruitment_year_rollover(self):
        from recruitment import notices
        b=dict(name='GSECL',state='Gujarat',kind='State PSU',tags='',url='https://www.gsecl.in/career/')
        html="""<a href="/jobs2026.pdf">Recruitment of Trainee Engineers</a>
        <a href="/future.pdf">Recruitment of Trainee Engineers 2027</a>
        <a href="/jobs2025.pdf">Recruitment of Trainee Engineers</a>"""
        for day,expected in [(date(2026,12,31),2),(date(2027,1,1),2),
                             (date(2027,3,1),2),(date(2027,3,2),1)]:
            with self.subTest(day=day):
                items=notices(b,html,day)
                self.assertEqual(len(items),expected)
                self.assertTrue(all(i['stage']=='Notice' and not
                    ({'opens','close','deadline','apply'} & i.keys()) for i in items))
                self.assertFalse(any(i['url'].endswith('/jobs2025.pdf') for i in items))

    def test_gujarat_mirrors(self):
        from recruitment import reconcile_gujarat
        data=dict(items=[dict(url='https://gujarathighcourt.nic.in/999_999_2026_12_21_145.pdf',site='Gujarat High Court',title='Detailed Advertisement')],checked='2026-12-26')
        reconcile_gujarat(data)
        reconcile_gujarat(data)
        jobs=[i for i in data['items'] if i.get('opens')]
        self.assertEqual(len(jobs),4)
        self.assertTrue(all(i['level']==3 and i['stage']=='Upcoming' for i in jobs))
        self.assertEqual(len({i['url'] for i in jobs}),4)

    def test_compressed_feed(self):
        self.assertEqual(decode(gzip.compress(b'Official notice'),8),b'Official')

    def test_listing_cannot_imply_open(self):
        a='<a href="/2026.pdf">Recruitment examination notice</a>'
        raw=a+a+a.replace('/2026','https://example.com/2026')
        rows=parse_board('Assam PSC','Assam','https://apsc.nic.in/',raw,date(2026,12,24))
        self.assertEqual(len(rows),1)
        self.assertNotIn('close',rows[0])

    def test_official_notice_year_rollover(self):
        base='https://bceceboard.bihar.gov.in/'
        html="""<a href="/pdf_Seat/PGAAC26_SM_R5.pdf">Seat Matrix of PGMAC[AYUSH]-2026 Stray Vacancy Round-II</a>
        <a href="/new.pdf">Examination notification 2027 for candidates</a>
        <a href="/old.pdf">Examination notification 2025 for candidates</a>
        <a href="/date2026.pdf">Recruitment notice for application submission</a>
        <a href="https://example.com/outside.pdf">Recruitment notice 2026 for candidates</a>"""
        for day,expected in [(date(2026,12,31),3),(date(2027,1,1),3),
                             (date(2027,3,1),3),(date(2027,3,2),1)]:
            with self.subTest(day=day):
                items=parse_board('BCECEB','Bihar',base,html,day)
                self.assertEqual(len(items),expected)
                self.assertTrue(all(i['stage']=='Notice' and not
                    ({'opens','close','deadline','apply'} & i.keys()) for i in items))
                self.assertEqual(any(i['url'].endswith('/pdf_Seat/PGAAC26_SM_R5.pdf') for i in items),expected==3)
                self.assertFalse(any(i['url'].endswith('/old.pdf') for i in items))

    def test_result_expiry(self):
        rows=[dict(id='cycle',stage='Applications'),dict(id='next',stage='Result',title='Preliminary result')]
        for day,count in [(15,2),(16,1)]:
            result=dict(results={'cycle':'2026-12-01'},items=rows.copy())
            retire(result,date(2026,12,day))
            self.assertEqual(len(result['items']),count)
            self.assertEqual(result['items'][-1]['id'],'next')

    def test_match_dates(self):
        record=dict(opens='2026-12-01',close='2026-12-31',pay='2026-12-30')
        html='Application Begin : 01/12/2026 Pay Exam Fee Last Date : 30/12/2026 Last Date for Apply Online : 31/12/2026'
        self.assertTrue(compare(record,html))
        self.assertFalse(compare(record,html.replace('30/12','29/12')))
        self.assertEqual(record['status'],'Review required')

    def test_cycle(self):
        item=dict(site='BPSC',title='Final Results : Officer (Advt. No. 16/2026)',url='https://bpsc.bihar.gov.in/x.pdf')
        identify(item)
        self.assertEqual(item['id'],'bpsc-16-2026')
    def test_agreement_and_conflict(self):
        a=dict(origin="one",url="https://a",deadline="2027-01-11T23:50:00+05:30")
        b=dict(a,url="https://b")
        self.assertEqual(reconcile([a,b])['status'],'One official record')
        b.update(origin="two")
        self.assertEqual(reconcile([a,b])['status'],'Cross-checked')
        b.update(deadline="2027-01-12T23:50:00+05:30")
        self.assertNotIn('deadline',reconcile([a,b]))

    def test_allowlist_and_duplicates(self):
        page='<a href="/notice.pdf">Important recruitment notice</a>'
        notices=list(parse("BPSC",page*2+page.replace('/notice','https://example.org/notice')))
        self.assertEqual(len(notices),1)
        self.assertEqual(notices[0]['category'],'Jobs')

    def test_archive(self):
        page='<table><tr><td><content>Inviting online applications for test</content></td><td><a class="orange-text" href="/file.pdf">More</a></td></tr></table>'
        self.assertEqual(next(parse("NTA",page))['stage'],'Applications')

if __name__=='__main__':unittest.main()
