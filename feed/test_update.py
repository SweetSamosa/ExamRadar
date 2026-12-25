import unittest
from update import parse,reconcile
from discovery import candidate,retain
from regional import rows
import gzip,json
from national import parse_board,decode,DIRECTORY
from datetime import date
from catalog import compare,retire,identify

class Checks(unittest.TestCase):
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
        self.assertEqual(len(boards),len({r['url'] for r in boards}))
        self.assertTrue(all(r['url'].startswith('https://') for r in boards))

    def test_compressed_feed(self):
        self.assertEqual(decode(gzip.compress(b'Official notice'),8),b'Official')

    def test_listing_cannot_imply_open(self):
        a='<a href="/2026.pdf">Recruitment examination notice</a>'
        raw=a+a+a.replace('/2026','https://example.com/2026')
        rows=parse_board('Assam PSC','Assam','https://apsc.nic.in/',raw,date(2026,12,24))
        self.assertEqual(len(rows),1)
        self.assertNotIn('close',rows[0])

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
