import unittest
from datetime import date
from catalog import compare,retire,identify
from update import parse,reconcile

class Checks(unittest.TestCase):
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
