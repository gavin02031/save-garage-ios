# Save Garage iOS Xbox Live broker. GNU GPL v3; see LICENSE.
"""iOS Xbox Live broker: same exchange/close/restart contract as the Windows native broker.

Sign-in tokens arrive from the iOS shell (ASWebAuthenticationSession). This broker
does the XAL chain, signs Title Hub and Connected Storage requests, and never
writes a refresh token to disk."""
from __future__ import annotations

import base64
import json
import os
import ssl
import threading
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlsplit

from . import p256, xal_auth, xal_sign
from . import common
from .common import LinkLost, ToolError, require_gta6, target_metadata
from .errors import CodedError

TITLEHUB_HOST = 'titlehub.xboxlive.com'
STORAGE_HOST = 'titlestorage.xboxlive.com'
SESSION = threading.local()
_LOCK = threading.Lock()
_STATE = {
    'access_token': '',
    'refresh_token': '',
    'private_key': None,
    'auth': None,
}


def ios_host():
    return os.environ.get('SAVEGARAGE_SHELL', '').startswith('ios/') or os.sys.platform == 'ios'


def cloud_supported():
    return os.name == 'nt' or ios_host()


def _key_path(data_dir):
    return Path(data_dir) / 'xbox-ios-device.key'


def load_or_create_key(data_dir):
    path = _key_path(data_dir)
    try:
        raw = path.read_bytes()
        if len(raw) == 32:
            return p256.private_from_bytes(raw)
    except OSError:
        pass
    key = p256.generate_private()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(p256.private_to_bytes(key))
    try:
        os.chmod(path, 0o600)
    except OSError:
        pass
    return key


def set_session(*, access_token='', refresh_token='', data_dir=None):
    with _LOCK:
        if access_token:
            _STATE['access_token'] = access_token
        if refresh_token:
            _STATE['refresh_token'] = refresh_token
        if data_dir and _STATE['private_key'] is None:
            _STATE['private_key'] = load_or_create_key(data_dir)
        _STATE['auth'] = None


def clear_session():
    with _LOCK:
        _STATE['access_token'] = ''
        _STATE['refresh_token'] = ''
        _STATE['auth'] = None


def session_public():
    with _LOCK:
        auth = _STATE['auth'] or {}
        return {
            'signedIn': bool(_STATE['access_token'] or auth),
            'gamertag': auth.get('gamertag') or '',
            'xuid': auth.get('xuid') or '',
        }


def _ensure_auth(data_dir, force=False):
    with _LOCK:
        if _STATE['private_key'] is None:
            _STATE['private_key'] = load_or_create_key(data_dir)
        if _STATE['auth'] and not force:
            return _STATE['auth']
        token = _STATE['access_token']
        if not token:
            raise CodedError('xbox_ios_signin_required',
                             'Sign in with Microsoft on this iPhone or iPad first.')
        auth = xal_auth.authenticate(token, _STATE['private_key'])
        _STATE['auth'] = auth
        return auth


def _allowed(url, target):
    if not isinstance(url, str) or any(c in url for c in '\\# \t\r\n'):
        return False
    parts = urlsplit(url)
    if parts.scheme != 'https' or parts.port not in (None, 443) or not parts.hostname:
        return False
    host = parts.hostname.lower()
    if host == TITLEHUB_HOST and parts.path.startswith('/users/xuid('):
        return True
    if host == STORAGE_HOST and parts.path.startswith('/connectedstorage/users/xuid('):
        scid = (target or {}).get('scid') or ''
        if scid and scid != '00000000-0000-0000-0000-000000000000':
            return ('/scids/' + scid) in parts.path or ('/scids/' + scid.lower()) in parts.path.lower()
        return True
    return False


class IOSIdentity:
    strategy = 'ios-xal'
    native_signing = True
    sandbox = 'RETAIL'
    relying_party = 'http://xboxlive.com'
    device_present = True

    def __init__(self, broker):
        self.broker = broker
        self.xuid = broker.target['xuid']
        self.token = self
        self.signer = None

    def validate(self):
        if not self.broker.state.get('server_profile_verified'):
            raise ToolError('iOS Xbox Live session is not authenticated')

    def authorization_header(self):
        return 'NativeBroker-PerRequest-Credentials'

    def summary(self):
        self.validate()
        return {'xuid': self.xuid, 'gamertag': self.broker.state.get('gamertag'), 'strategy': 'ios-xal',
                'server_profile_verified': True, 'signature': True, 'sandbox': self.sandbox,
                'device_present': True, 'credential_source': 'iOS Xbox Live sign-in'}


class IOSBroker:
    def __init__(self, target=None, *, data_dir, scripts_dir=None):
        self.data_dir = Path(data_dir)
        self.dropped = False
        self.stream = True
        self.restarts = 0
        if target:
            self.target = require_gta6(target_metadata(target))
            if not self.target.get('xuid'):
                raise ToolError('iOS broker requires a confirmed account XUID')
        else:
            self.target = {'xuid': '', 'scid': '00000000-0000-0000-0000-000000000000', 'pfn': ''}
        auth = _ensure_auth(self.data_dir)
        if self.target['xuid'] and self.target['xuid'] != auth['xuid']:
            raise CodedError('xbox_account_changed', 'The signed-in Xbox account changed')
        self.target['xuid'] = auth['xuid']
        self.state = {
            'ready': True,
            'xuid': auth['xuid'],
            'gamertag': auth['gamertag'],
            'server_profile_verified': True,
            'source': 'iOS-Xbox-Live',
        }

    def drop(self):
        self.dropped = True
        self.stream = None

    def restart(self):
        self.restarts += 1
        self.dropped = False
        self.stream = True
        auth = _ensure_auth(self.data_dir, force=True)
        self.target['xuid'] = auth['xuid']
        self.state.update(xuid=auth['xuid'], gamertag=auth['gamertag'], server_profile_verified=True)

    def close(self):
        self.stream = None
        self.dropped = False

    def exchange(self, payload):
        if payload.get('command') == 'close':
            return {'status': 200, 'headers': {}, 'body_base64': ''}
        if self.stream is None and not self.dropped:
            raise ToolError('Native broker connection is closed')
        if payload.get('command') != 'http':
            raise ToolError('Unknown iOS broker command')
        method = str(payload.get('method') or 'GET').upper()
        url = payload.get('url') or ''
        if not _allowed(url, self.target):
            raise ToolError('Refused an unexpected Xbox cloud address')
        body = base64.b64decode(payload.get('body_base64') or '')
        headers = {str(k): str(v) for k, v in (payload.get('headers') or {}).items()}
        force = bool(payload.get('force_refresh'))
        auth = _ensure_auth(self.data_dir, force=force)
        authorization = auth['authorization']
        key = _STATE['private_key']
        headers['Authorization'] = authorization
        headers['Signature'] = xal_sign.sign_request(key, method=method, url=url, body=body,
                                                     authorization=authorization)
        req = urllib.request.Request(url, data=body or None, method=method)
        for name, value in headers.items():
            if name.lower() in {'host', 'content-length', 'cookie'}:
                continue
            req.add_header(name, value)
        opener = urllib.request.build_opener(
            urllib.request.HTTPSHandler(context=common.ssl_context()))
        try:
            with opener.open(req, timeout=30) as response:
                raw = response.read()
                return {'status': response.status,
                        'headers': {k: v for k, v in response.headers.items()},
                        'body_base64': base64.b64encode(raw).decode('ascii')}
        except urllib.error.HTTPError as exc:
            raw = exc.read()
            if exc.code == 401 and not force:
                _ensure_auth(self.data_dir, force=True)
            return {'status': exc.code,
                    'headers': {k: v for k, v in (exc.headers.items() if exc.headers else [])},
                    'body_base64': base64.b64encode(raw).decode('ascii')}
        except OSError as exc:
            raise LinkLost(type(exc).__name__, sent=True) from None


def start(target=None, *, data_dir, scripts_dir=None, log=None):
    return IOSBroker(target, data_dir=data_dir, scripts_dir=scripts_dir)
