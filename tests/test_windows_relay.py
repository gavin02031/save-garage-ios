"""Windows Upload Relay: settings, PIN check, write routing and clear error messages."""
import json
import os
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'engine'))
from xbox_cloud import lan_relay
from xbox_cloud.errors import CodedError

XUID = '2533274790000000'
SCID = '00000000-0000-0000-0000-00007952987a'


class FakeRelay(BaseHTTPRequestHandler):
    pin = '482913'
    calls = []
    started = False
    broker_fail = None

    def log_message(self, *args):
        pass

    def _send(self, status, obj):
        raw = obj if isinstance(obj, bytes) else json.dumps(obj).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path != '/health':
            return self._send(404, {'ok': False})
        body = {'ok': True, 'service': 'save-garage-relay', 'version': '1.0.0', 'hostname': 'GAMING-PC',
                'ips': ['127.0.0.1'], 'pinRequired': True, 'xboxAppReady': True}
        given = self.headers.get('X-Relay-Pin')
        if given is not None:
            body['pinValid'] = given == self.pin
        self._send(200, body)

    def do_POST(self):
        length = int(self.headers.get('Content-Length') or 0)
        payload = json.loads(self.rfile.read(length) or b'{}')
        if self.headers.get('X-Relay-Pin') != self.pin:
            return self._send(401, {'ok': False, 'error': 'pin_rejected'})
        FakeRelay.calls.append((self.path, payload))
        if self.path == '/v1/broker/start':
            if FakeRelay.broker_fail:
                return self._send(503, {'ok': False, 'error': 'broker_unavailable', 'detail': FakeRelay.broker_fail})
            FakeRelay.started = True
            return self._send(200, {'ok': True, 'ready': True, 'xuid': payload.get('xuid') or XUID,
                                    'gamertag': 'LeonidaGamer', 'server_profile_verified': True})
        if self.path == '/v1/broker/exchange':
            if not FakeRelay.started:
                return self._send(503, {'ok': False, 'error': 'broker_not_started'})
            return self._send(200, {'status': 200, 'headers': {'etag': 'abc'}, 'body_base64': ''})
        if self.path == '/v1/broker/close':
            FakeRelay.started = False
            return self._send(200, {'ok': True})
        self._send(404, {'ok': False})


class LocalBroker:
    def __init__(self):
        self.target = {'xuid': XUID, 'scid': SCID}
        self.state = {'ready': True, 'server_profile_verified': True}
        self.seen = []
        self.closed = False

    def exchange(self, payload):
        self.seen.append(payload)
        return {'status': 200, 'headers': {}, 'body_base64': ''}

    def close(self):
        self.closed = True

    def drop(self):
        pass

    def restart(self):
        pass


class WindowsRelayTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = ThreadingHTTPServer(('127.0.0.1', 0), FakeRelay)
        cls.port = cls.server.server_address[1]
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        FakeRelay.calls = []
        FakeRelay.started = False
        FakeRelay.broker_fail = None

    def tearDown(self):
        self.tmp.cleanup()

    def save(self, pin='482913', enabled=True, port=None):
        return lan_relay.save_config(self.root, {'host': '127.0.0.1', 'port': port or self.port,
                                                 'pin': pin, 'enabled': enabled})

    def test_config_persists_and_clears(self):
        self.assertFalse(lan_relay.public_config(self.root)['configured'])
        saved = self.save()
        self.assertTrue(saved['configured'])
        again = lan_relay.load_config(self.root)
        self.assertEqual(again['host'], '127.0.0.1')
        self.assertEqual(again['pin'], '482913')
        self.assertTrue(again['enabled'])
        self.assertEqual((self.root / 'relay.json').stat().st_mode & 0o777, 0o600)
        cleared = lan_relay.clear_config(self.root)
        self.assertFalse(cleared['configured'])
        self.assertFalse((self.root / 'relay.json').exists())

    def test_config_rejects_bad_values(self):
        with self.assertRaises(CodedError):
            lan_relay.save_config(self.root, {'host': 'bad host!', 'port': 8787, 'pin': '123456'})
        with self.assertRaises(CodedError):
            lan_relay.save_config(self.root, {'host': '192.168.1.42', 'port': 8787, 'pin': '12'})
        saved = lan_relay.save_config(self.root, {'host': 'http://192.168.1.42:8787', 'pin': '123456'})
        self.assertEqual(saved['host'], '192.168.1.42')
        self.assertEqual(saved['port'], 8787)

    def test_health_and_pin(self):
        self.save()
        result = lan_relay.test(self.root)
        self.assertTrue(result['ok'])
        self.assertTrue(result['pinValid'])
        self.assertEqual(result['hostname'], 'GAMING-PC')
        self.assertIn('latencyMs', result)
        self.save(pin='000000')
        bad = lan_relay.test(self.root)
        self.assertFalse(bad['ok'])
        self.assertFalse(bad['pinValid'])
        self.assertIn('rejected the PIN', bad['message'])

    def test_unreachable_names_the_relay(self):
        self.save(port=9)
        with self.assertRaises(CodedError) as caught:
            lan_relay.test(self.root)
        self.assertEqual(caught.exception.code, 'xbox_relay_unreachable')
        self.assertIn('127.0.0.1:9', caught.exception.detail)
        self.assertIn('Start-SaveGarage-Relay.bat', caught.exception.detail)

    def test_reads_stay_local_and_writes_go_to_relay(self):
        self.save()
        local = LocalBroker()
        router = lan_relay.wrap(local, self.root)
        url = 'https://titlestorage.xboxlive.com/connectedstorage/users/xuid(%s)/scids/%s' % (XUID, SCID)
        router.exchange({'command': 'http', 'method': 'GET', 'url': url, 'headers': {}, 'body_base64': ''})
        self.assertEqual(len(local.seen), 1)
        self.assertEqual(FakeRelay.calls, [])
        reply = router.exchange({'command': 'http', 'method': 'POST', 'url': url + '/lock', 'headers': {}, 'body_base64': ''})
        self.assertEqual(reply['status'], 200)
        self.assertEqual(len(local.seen), 1)
        paths = [c[0] for c in FakeRelay.calls]
        self.assertEqual(paths, ['/v1/broker/start', '/v1/broker/exchange'])
        self.assertEqual(FakeRelay.calls[0][1]['xuid'], XUID)
        self.assertEqual(FakeRelay.calls[1][1]['method'], 'POST')
        router.exchange({'command': 'http', 'method': 'PUT', 'url': url + '/file', 'headers': {}, 'body_base64': 'AA=='})
        router.exchange({'command': 'http', 'method': 'DELETE', 'url': url + '/lock?x=1', 'headers': {}, 'body_base64': ''})
        self.assertEqual([c[0] for c in FakeRelay.calls].count('/v1/broker/start'), 1)

    def test_write_without_relay_explains_setup(self):
        local = LocalBroker()
        router = lan_relay.wrap(local, self.root)
        with self.assertRaises(CodedError) as caught:
            router.exchange({'command': 'http', 'method': 'POST', 'url': 'https://titlestorage.xboxlive.com/x', 'headers': {}})
        self.assertEqual(caught.exception.code, 'xbox_relay_required')
        self.assertIn('Windows Upload Relay', caught.exception.detail)
        self.assertIn('Xbox Cloud tab', caught.exception.detail)
        self.assertEqual(local.seen, [])
        router.exchange({'command': 'http', 'method': 'GET', 'url': 'https://titlestorage.xboxlive.com/x', 'headers': {}})
        self.assertEqual(len(local.seen), 1)

    def test_disabled_relay_is_not_used(self):
        self.save(enabled=False)
        router = lan_relay.wrap(LocalBroker(), self.root)
        with self.assertRaises(CodedError) as caught:
            router.exchange({'command': 'http', 'method': 'PUT', 'url': 'https://titlestorage.xboxlive.com/x', 'headers': {}})
        self.assertEqual(caught.exception.code, 'xbox_relay_required')

    def test_wrong_pin_on_write(self):
        self.save(pin='111111')
        router = lan_relay.wrap(LocalBroker(), self.root)
        with self.assertRaises(CodedError) as caught:
            router.exchange({'command': 'http', 'method': 'POST', 'url': 'https://titlestorage.xboxlive.com/x', 'headers': {}})
        self.assertEqual(caught.exception.code, 'xbox_relay_pin')
        self.assertIn('rejected the PIN', caught.exception.detail)

    def test_broker_failure_is_reported(self):
        self.save()
        FakeRelay.broker_fail = 'No Xbox app account is signed in'
        router = lan_relay.wrap(LocalBroker(), self.root)
        with self.assertRaises(CodedError) as caught:
            router.exchange({'command': 'http', 'method': 'POST', 'url': 'https://titlestorage.xboxlive.com/x', 'headers': {}})
        self.assertEqual(caught.exception.code, 'xbox_relay_broker')
        self.assertIn('No Xbox app account is signed in', caught.exception.detail)

    def test_controller_exposes_relay_action_and_wraps_ios_broker(self):
        source = (ROOT / 'engine' / 'xbox_cloud' / 'controller.py').read_text(encoding='utf-8')
        self.assertIn("if action == 'relay':", source)
        self.assertIn('lan_relay.wrap(', source)
        view = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorView.swift').read_text(encoding='utf-8')
        self.assertIn('WindowsRelayCard()', view)
        plist = (ROOT / 'ios' / 'SaveGarageLeonida' / 'Info.plist').read_text(encoding='utf-8')
        self.assertIn('NSLocalNetworkUsageDescription', plist)
        self.assertIn('NSAllowsLocalNetworking', plist)

    def test_relay_script_is_powershell_51_and_uses_tcp_listener(self):
        script = (ROOT / 'windows-relay' / 'SaveGarageRelay.ps1').read_text(encoding='utf-8')
        self.assertIn('System.Net.Sockets.TcpListener', script)
        self.assertNotIn('HttpListener', script)
        self.assertNotIn('??', script)
        self.assertNotIn('-AsHashtable', script)
        for name in ('launch_xbox_app_broker.ps1', 'native_storage_broker.ps1'):
            self.assertEqual((ROOT / 'windows-relay' / name).read_bytes(),
                             (ROOT / 'engine' / 'xbox_cloud' / 'windows' / name).read_bytes())
        bat = (ROOT / 'windows-relay' / 'Start-SaveGarage-Relay.bat').read_text(encoding='utf-8')
        self.assertIn('powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SaveGarageRelay.ps1"', bat)


if __name__ == '__main__':
    unittest.main()
