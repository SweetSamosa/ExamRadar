import unittest, hashlib
from push import changes, ENDPOINT
class PushTests(unittest.TestCase):
    def test_update(self):
        row=dict(id="guide",url="https://example.gov.in",title="Guide")
        def feed(**props):return dict(items=[dict(row,**props)])
        self.assertFalse(changes(feed(),feed(seen="2027-01-01")))
        key=hashlib.sha256(b"guide").hexdigest()
        self.assertEqual(changes(feed(),feed(resultDate="2026-12-24"))[key],"Result")
        self.assertEqual(changes(feed(),feed(notices=[dict(url="new",title="Updated",stage="Correction")]))[key],"Correction")
    def test_hosts(self):
        self.assertTrue(ENDPOINT.fullmatch("https://fcm.googleapis.com/fcm/send/example"))
        self.assertFalse(ENDPOINT.fullmatch("https://example.com/"))
if __name__=="__main__":unittest.main()
