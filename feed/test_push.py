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
    def test_dispatch(self):
        import push, os,base64
        from unittest.mock import patch,MagicMock
        from cryptography.hazmat.primitives.asymmetric import ec
        from cryptography.hazmat.primitives import serialization as ser
        key=ec.generate_private_key(ec.SECP256R1())
        pem=key.private_bytes(ser.Encoding.PEM,ser.PrivateFormat.PKCS8,ser.NoEncryption()).decode()
        def enc(value):return base64.urlsafe_b64encode(value).decode().rstrip('=')
        def doc(**fields):return {'fields':{k:{'stringValue':v} for k,v in fields.items()}}
        public=ec.generate_private_key(ec.SECP256R1()).public_key().public_bytes(ser.Encoding.X962,ser.PublicFormat.UncompressedPoint)
        device=doc(endpoint='https://fcm.googleapis.com/fcm/send/example',auth=enc(os.urandom(16)),p256dh=enc(public),topics=hashlib.sha256(b'guide').hexdigest())
        row=dict(id='guide',url='https://example.gov.in')
        with patch('push.request',side_effect=[doc(privateKey=pem),{'documents':[device]}]),patch('requests.sessions.Session.send',return_value=MagicMock(status_code=201)) as sent:
            push.notify('test',{'items':[row]},{'items':[dict(row,resultDate='2026-12-24')]})
            self.assertEqual(sent.call_count,1)

    def test_hosts(self):
        self.assertTrue(ENDPOINT.fullmatch("https://fcm.googleapis.com/fcm/send/example"))
        self.assertFalse(ENDPOINT.fullmatch("https://example.com/"))
if __name__=="__main__":unittest.main()
