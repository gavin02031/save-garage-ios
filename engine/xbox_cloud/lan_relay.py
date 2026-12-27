# Save Garage iOS Windows Upload Relay client. GNU GPL v3; see LICENSE.
"""Send Xbox Connected Storage writes from the iPhone through the Windows Upload Relay.

Xbox Connected Storage lets the iPhone's own sign-in read GTA VI saves, but refuses its write lock
(AcquireLock: HTTP 403, service code 2016). The Windows relay (windows-relay/SaveGarageRelay.ps1) runs the
upstream Xbox app broker on the PC, which signs and sends the request with the Xbox app's own sign-in.

This module keeps the relay settings (host, port, PIN, enabled) in the Xbox cloud data folder and wraps the
iOS broker: reads (GET) stay on the iPhone, and every other Connected Storage request (the lock, uploads,
lock release) goes to the relay when it is enabled."""
from __future__ import annotations

import ipaddress
import json
import re
import socket
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlsplit

from .common import LinkLost, ToolError
from .errors import CodedError

DEFAULT_PORT = 8787
CONFIG_NAME = 'relay.json'
HOST_RE = re.compile(r'^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$')
PIN_RE = re.compile(r'^[0-9]{6}$')
_LOCK = threading.RLock()

NO_RELAY = ('Xbox Cloud writes need the Windows Upload Relay. On your Windows PC, run '
            'Start-SaveGarage-Relay.bat, then enter its IP address and PIN in the Xbox Cloud tab '
            'under Windows Upload Relay. Downloading and editing stay on this iPhone.')


def _path(root):
    return Path(root) / CONFIG_NAME


def load_config(root):
    try:
        data = json.loads(_path(root).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        data = {}
    if not isinstance(data, dict):
        data = {}
    try:
        port = int(data.get('port') or DEFAULT_PORT)
    except (TypeError, ValueError):
        port = DEFAULT_PORT
    return {
        'host': str(data.get('host') or ''),
        'port': port,
        'pin': str(data.get('pin') or ''),
        'enabled': bool(data.get('enabled')),
    }


def public_config(root):
    cfg = load_config(root)
    return {
        'host': cfg['host'],
        'port': cfg['port'],
        'pin': cfg['pin'],
        'enabled': cfg['enabled'],
        'configured': bool(cfg['host'] and cfg['pin']),
    }


def normalize_host(value):
    host = str(value or '').strip()
    if '://' in host:
        host = urlsplit(host).hostname or ''
    host = host.strip().strip('/')
    if host.count(':') == 1 and not host.startswith('['):
        host = host.split(':', 1)[0]
    if not host:
        raise CodedError('xbox_relay_bad_config', 'Enter the IP address shown by Start-SaveGarage-Relay.bat.')
    try:
        ipaddress.ip_address(host)
        return host
    except ValueError:
        pass
    if not HOST_RE.fullmatch(host):
        raise CodedError('xbox_relay_bad_config', 'That relay address is not a valid IP address or host name.')
    return host


def save_config(root, body):
    current = load_config(root)
    host = normalize_host(body.get('host', current['host']))
    try:
        port = int(body.get('port', current['port']) or DEFAULT_PORT)
    except (TypeError, ValueError):
        raise CodedError('xbox_relay_bad_config', 'The relay port must be a number, usually 8787.') from None
    if not 1 <= port <= 65535:
        raise CodedError('xbox_relay_bad_config', 'The relay port must be between 1 and 65535.')
    pin = str(body.get('pin', current['pin']) or '').strip()
    if not PIN_RE.fullmatch(pin):
        raise CodedError('xbox_relay_bad_config', 'The relay PIN is the 6-digit number shown on the PC.')
    enabled = body.get('enabled', True)
    cfg = {'host': host, 'port': port, 'pin': pin, 'enabled': bool(enabled)}
    path = _path(root)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(cfg, indent=2), encoding='utf-8')
    try:
        path.chmod(0o600)
    except OSError:
        pass
    return public_config(root)


def clear_config(root):
    try:
        _path(root).unlink()
    except FileNotFoundError:
        pass
    return public_config(root)


def active(root):
    cfg = load_config(root)
    return cfg if cfg['enabled'] and cfg['host'] and cfg['pin'] else None


def _where(cfg):
    return '%s:%s' % (cfg['host'], cfg['port'])


def _unreachable(cfg, why=''):
    text = ('Could not reach Windows Relay at %s. Make sure Start-SaveGarage-Relay.bat is running on your PC '
            'and both devices are on the same Wi-Fi/LAN.' % _where(cfg))
    if why:
        text += ' (%s)' % why
    return CodedError('xbox_relay_unreachable', text[:300])


def _request(cfg, method, path, payload=None, pin=True, timeout=20):
    url = 'http://%s:%d%s' % (cfg['host'], int(cfg['port']), path)
    data = None if payload is None else json.dumps(payload, separators=(',', ':')).encode('utf-8')
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header('Accept', 'application/json')
    if data is not None:
        req.add_header('Content-Type', 'application/json')
    if pin:
        req.add_header('X-Relay-Pin', cfg['pin'])
    # Direct on the LAN: never through a proxy.
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(req, timeout=timeout) as response:
            raw = response.read()
            status = response.status
    except urllib.error.HTTPError as exc:
        raw = exc.read()
        status = exc.code
    except (socket.timeout, TimeoutError):
        raise _unreachable(cfg, 'timed out') from None
    except urllib.error.URLError as exc:
        reason = exc.reason
        if isinstance(reason, (socket.timeout, TimeoutError)):
            raise _unreachable(cfg, 'timed out') from None
        raise _unreachable(cfg, type(reason).__name__ if isinstance(reason, BaseException) else 'no connection') from None
    except OSError as exc:
        raise _unreachable(cfg, type(exc).__name__) from None
    try:
        body = json.loads(raw.decode('utf-8-sig') or '{}')
    except ValueError:
        body = {}
    if not isinstance(body, dict):
        body = {}
    if status == 401:
        raise CodedError('xbox_relay_pin', 'Windows Relay at %s rejected the PIN. Check the 6-digit PIN shown '
                         'in the relay window on your PC.' % _where(cfg))
    return status, body


def test(root, body=None):
    """Check /health, with the PIN, against the saved relay or the values just typed."""
    body = body or {}
    cfg = load_config(root)
    if body.get('host'):
        cfg = dict(cfg)
        cfg['host'] = normalize_host(body.get('host'))
        try:
            cfg['port'] = int(body.get('port') or cfg['port'] or DEFAULT_PORT)
        except (TypeError, ValueError):
            raise CodedError('xbox_relay_bad_config', 'The relay port must be a number, usually 8787.') from None
        if body.get('pin'):
            cfg['pin'] = str(body.get('pin')).strip()
    if not cfg['host']:
        raise CodedError('xbox_relay_bad_config', 'Enter the IP address shown by Start-SaveGarage-Relay.bat.')
    started = time.monotonic()
    status, health = _request(cfg, 'GET', '/health', pin=False, timeout=6)
    if status != 200 or health.get('service') != 'save-garage-relay':
        raise CodedError('xbox_relay_unreachable', 'Something answered at %s, but it is not the Save Garage '
                         'Windows Relay (HTTP %s).' % (_where(cfg), status))
    result = {
        'ok': True,
        'reachable': True,
        'hostname': str(health.get('hostname') or ''),
        'version': str(health.get('version') or ''),
        'xboxAppReady': bool(health.get('xboxAppReady')),
        'pinValid': None,
    }
    if cfg['pin']:
        status, checked = _request(cfg, 'GET', '/health', pin=True, timeout=6)
        result['pinValid'] = bool(checked.get('pinValid')) if status == 200 else False
        if checked.get('gamertag'):
            result['gamertag'] = str(checked.get('gamertag'))
    result['latencyMs'] = int(round((time.monotonic() - started) * 1000))
    if result['pinValid'] is False:
        result['ok'] = False
        result['message'] = 'Windows Relay at %s rejected the PIN.' % _where(cfg)
    elif not result['xboxAppReady']:
        result['message'] = 'Connected to %s, but the Xbox app is not installed for that Windows user.' % (
            result['hostname'] or _where(cfg))
    else:
        result['message'] = 'Connected to %s.' % (result['hostname'] or _where(cfg))
    return result


def dispatch(root, body):
    op = str((body or {}).get('op') or 'get')
    if op == 'get':
        return public_config(root)
    if op == 'save':
        return save_config(root, body or {})
    if op == 'clear':
        return clear_config(root)
    if op == 'test':
        return test(root, body or {})
    raise CodedError('bad_request', 'Unknown relay operation')


class RelayBroker:
    """The relay side of the broker contract: start, exchange, close, restart, drop."""

    def __init__(self, root, target):
        self.root = Path(root)
        self.target = dict(target or {})
        self.started_for = None
        self.state = {}

    def _cfg(self):
        cfg = active(self.root)
        if not cfg:
            raise CodedError('xbox_relay_required', NO_RELAY)
        return cfg

    def ensure_started(self, cfg):
        key = (cfg['host'], cfg['port'], cfg['pin'], self.target.get('xuid', ''), self.target.get('scid', ''))
        if self.started_for == key:
            return
        status, reply = _request(cfg, 'POST', '/v1/broker/start', {
            'xuid': str(self.target.get('xuid') or ''),
            'scid': str(self.target.get('scid') or ''),
        }, timeout=120)
        if status != 200 or not reply.get('ready'):
            detail = str(reply.get('detail') or reply.get('error') or ('HTTP %s' % status))
            raise CodedError('xbox_relay_broker', ('Windows Relay at %s could not use the Xbox app: %s' % (
                _where(cfg), detail))[:300])
        want = str(self.target.get('xuid') or '')
        if want and str(reply.get('xuid') or '') != want:
            raise CodedError('xbox_relay_account', 'The Xbox app on the Windows relay PC is signed in to a '
                             'different Xbox account than this iPhone.')
        self.state = {'ready': True, 'xuid': reply.get('xuid'), 'gamertag': reply.get('gamertag'),
                      'server_profile_verified': True}
        self.started_for = key

    def exchange(self, payload):
        cfg = self._cfg()
        for attempt in (1, 2):
            self.ensure_started(cfg)
            status, reply = _request(cfg, 'POST', '/v1/broker/exchange', payload, timeout=90)
            if status == 503 and reply.get('error') == 'broker_not_started' and attempt == 1:
                self.started_for = None          # the relay restarted: start its broker again
                continue
            if status != 200:
                detail = str(reply.get('detail') or reply.get('error') or ('HTTP %s' % status))
                self.started_for = None
                raise CodedError('xbox_relay_broker', ('Windows Relay at %s failed: %s' % (_where(cfg), detail))[:300])
            if reply.get('native_error'):
                raise ToolError('Native request failed: ' + str(reply.get('hresult')) + ' / ' +
                                str(reply.get('stage')) + ' / ' + str(reply.get('native_error')) + ' / ' +
                                str(reply.get('diagnostic', '')))
            return reply
        raise LinkLost('relay broker did not start', sent=False)

    def close(self):
        self.started_for = None
        cfg = active(self.root)
        if cfg:
            try:
                _request(cfg, 'POST', '/v1/broker/close', {}, timeout=6)
            except ToolError:
                pass


class RelayRouter:
    """Wraps the iOS broker. GET stays on the phone; writes go to the relay when it is enabled."""

    def __init__(self, local, root):
        self.local = local
        self.root = Path(root)
        self.relay = RelayBroker(root, getattr(local, 'target', {}))

    def __getattr__(self, name):
        return getattr(self.local, name)

    @property
    def target(self):
        return self.local.target

    @property
    def state(self):
        return self.local.state

    def _write_goes_to_relay(self, payload):
        if payload.get('command') != 'http':
            return False
        return str(payload.get('method') or 'GET').upper() != 'GET'

    def exchange(self, payload):
        if self._write_goes_to_relay(payload):
            self.relay.target = dict(self.local.target or {})
            if not active(self.root):
                raise CodedError('xbox_relay_required', NO_RELAY)
            return self.relay.exchange(payload)
        return self.local.exchange(payload)

    def drop(self):
        self.relay.started_for = None
        if hasattr(self.local, 'drop'):
            self.local.drop()

    def restart(self):
        self.relay.started_for = None
        if hasattr(self.local, 'restart'):
            self.local.restart()

    def close(self):
        self.relay.close()
        self.local.close()


def wrap(local, root):
    if isinstance(local, RelayRouter):
        return local
    return RelayRouter(local, root)
