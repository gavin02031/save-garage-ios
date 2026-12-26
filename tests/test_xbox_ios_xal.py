"""iOS Xbox Live signer, token chain and broker contract. Mocked HTTP; no live account."""
import base64
import json
import os
import struct
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / 'engine')]

from xbox_cloud import discovery, ios_broker, p256, xal_auth, xal_sign
from xbox_cloud.controller import Controller
import app


class SignTests(unittest.TestCase):
    def test_signature_header_layout(self):
        key = p256.generate_private()
        header = xal_sign.sign_request(
            key, method='GET',
            url='https://titlestorage.xboxlive.com/connectedstorage/users/xuid(1)/scids/00000000-0000-0000-0000-00007952987a',
            body=b'', authorization='XBL3.0 x=uhs;token', now=1_700_000_000)
        raw = base64.b64decode(header)
        version, filetime = struct.unpack('>IQ', raw[:12])
        self.assertEqual(version, 1)
        self.assertEqual(filetime, xal_sign.windows_filetime(1_700_000_000))
        self.assertEqual(len(raw), 12 + 64)
        payload = xal_sign.signature_payload(
            'GET',
            'https://titlestorage.xboxlive.com/connectedstorage/users/xuid(1)/scids/00000000-0000-0000-0000-00007952987a',
            'XBL3.0 x=uhs;token', b'', filetime)
        self.assertTrue(payload.startswith(struct.pack('>IBQB', 1, 0, filetime, 0)))
        self.assertIn(b'GET\0/connectedstorage/', payload)

    def test_jwk_has_p256_coords(self):
        jwk = p256.jwk(p256.generate_private())
        self.assertEqual((jwk['kty'], jwk['crv'], jwk['alg']), ('EC', 'P-256', 'ES256'))
        self.assertEqual(len(base64.urlsafe_b64decode(jwk['x'] + '==')), 32)


class FakeOpener:
    def __init__(self, answers):
        self.answers = list(answers)
        self.calls = []
        self.bodies = []

    def open(self, req, timeout=30):
        self.calls.append(req.full_url)
        self.bodies.append(json.loads(req.data.decode('utf-8')) if req.data else None)
        status, payload = self.answers.pop(0)
        body = json.dumps(payload).encode()

        class Resp:
            def __init__(self):
                self.status = status
            def read(self):
                return body
            def __enter__(self):
                return self
            def __exit__(self, *a):
                return False
        if status != 200:
            import urllib.error
            raise urllib.error.HTTPError(req.full_url, status, 'no', hdrs=None, fp=__import__('io').BytesIO(body))
        return Resp()


class TokenChainTests(unittest.TestCase):
    def test_xal_chain_builds_xbl3_header(self):
        opener = FakeOpener([
            (200, {'Token': 'user-token'}),
            (200, {'Token': 'device-token'}),
            (200, {'Token': 'xsts-token', 'DisplayClaims': {'xui': [{'uhs': 'userhash', 'xid': '1000', 'gtg': 'Tester'}]}}),
        ])
        auth = xal_auth.authenticate('access-token', p256.generate_private(), opener)
        self.assertEqual(auth['authorization'], 'XBL3.0 x=userhash;xsts-token')
        self.assertEqual(auth['xuid'], '1000')
        self.assertEqual(auth['gamertag'], 'Tester')
        self.assertEqual(opener.calls, [xal_auth.USER_URL, xal_auth.DEVICE_URL, xal_auth.XSTS_URL])

    def test_device_token_claims_win32(self):
        # AcquireLock refuses write locks to an 'iOS' device token (403 / 2016, platform restriction).
        opener = FakeOpener([(200, {'Token': 'device-token'})])
        xal_auth.device_token(p256.generate_private(), opener)
        props = opener.bodies[0]['Properties']
        self.assertEqual(props['DeviceType'], 'Win32')
        self.assertEqual(props['Version'], '10.0.19041.0')
        self.assertEqual(props['AuthMethod'], 'ProofOfPossession')

    def test_xerr_is_reported(self):
        opener = FakeOpener([(401, {'XErr': 2148916233})])
        with self.assertRaises(Exception) as caught:
            xal_auth.user_token('bad', opener)
        self.assertIn('2148916233', str(caught.exception) + getattr(caught.exception, 'detail', ''))


class BrokerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        ios_broker.clear_session()
        ios_broker.set_session(access_token='access', data_dir=self.tmp.name)

    def tearDown(self):
        ios_broker.clear_session()
        self.tmp.cleanup()

    def test_discovery_uses_ios_broker_exchange(self):
        broker = type('B', (), {})()
        broker.state = {'xuid': '1000'}
        pages = [
            {'status': 200, 'body_base64': base64.b64encode(json.dumps({
                'titles': [{'titleId': '2035456122', 'name': 'Grand Theft Auto VI',
                            'scid': '00000000-0000-0000-0000-00007952987a',
                            'pfn': 'RockstarGamesInc.28872443D20A7_k2ss7vbb13xte',
                            'titleHistory': {'lastTimePlayed': '2026-12-01T00:00:00Z'}}]
            }).encode()).decode()}
        ]
        broker.exchange = lambda payload: pages.pop(0)
        games = discovery.discover(broker, {})
        self.assertEqual(games[0]['id'], '2035456122')
        self.assertTrue(games[0]['ready'])

    def test_ios_host_marks_cloud_supported(self):
        with patch.dict(os.environ, {'SAVEGARAGE_SHELL': 'ios/1.69.1'}):
            self.assertTrue(ios_broker.cloud_supported())
            public = Controller(app).public()
            self.assertTrue(public['supported'])
            self.assertTrue(public['iosHost'])

    def test_linux_without_ios_shell_stays_unsupported(self):
        env = {k: v for k, v in os.environ.items() if k != 'SAVEGARAGE_SHELL'}
        with patch.dict(os.environ, env, clear=True):
            if os.name != 'nt' and sys.platform != 'ios':
                self.assertFalse(ios_broker.cloud_supported())


if __name__ == '__main__':
    unittest.main()


class IOSSSLCertTests(unittest.TestCase):
    def test_savegarage_ios_sets_ssl_cert_file_when_present(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location('savegarage_ios_test', ROOT / 'ios' / 'app' / 'savegarage_ios.py')
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        with tempfile.TemporaryDirectory() as tmp:
            pem = Path(tmp) / 'cacert.pem'
            pem.write_text('-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n', encoding='utf-8')
            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop('SSL_CERT_FILE', None)
                os.environ.pop('REQUESTS_CA_BUNDLE', None)
                chosen = mod.configure_ssl_certs(tmp)
                self.assertEqual(chosen, str(pem))
                self.assertEqual(os.environ.get('SSL_CERT_FILE'), str(pem))
                self.assertEqual(os.environ.get('REQUESTS_CA_BUNDLE'), str(pem))

    def test_common_ssl_context_passes_env_cafile(self):
        from xbox_cloud import common
        with tempfile.TemporaryDirectory() as tmp:
            pem = Path(tmp) / 'cacert.pem'
            pem.write_text('dummy', encoding='utf-8')
            with patch.dict(os.environ, {'SSL_CERT_FILE': str(pem)}), \
                 patch('ssl.create_default_context') as mock_ctx:
                common.ssl_context()
                mock_ctx.assert_called_once_with(cafile=str(pem))

    def test_stage_script_bundles_cacert_pem(self):
        script = (ROOT / 'ios' / 'scripts' / 'stage_payload.sh').read_text(encoding='utf-8')
        self.assertIn('cacert.pem', script)
        self.assertIn('certifi.where()', script)
