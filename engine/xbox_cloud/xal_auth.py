# Save Garage iOS Xbox Live auth. GNU GPL v3; see LICENSE.
"""Xbox Live XAL token chain for the iOS broker: user, device, XSTS."""
from __future__ import annotations

import json
import ssl
import urllib.error
import urllib.request
import uuid

from . import common, p256, xal_sign
from .errors import CodedError

USER_URL = 'https://user.auth.xboxlive.com/user/authenticate'
DEVICE_URL = 'https://device.auth.xboxlive.com/device/authenticate'
TITLE_URL = 'https://title.auth.xboxlive.com/title/authenticate'
XSTS_URL = 'https://xsts.auth.xboxlive.com/xsts/authorize'
XERR = {
    2148916227: 'xbox_account_banned',
    2148916233: 'xbox_account_missing',
    2148916235: 'xbox_account_country',
    2148916236: 'xbox_account_adult',
    2148916237: 'xbox_account_adult',
    2148916238: 'xbox_account_child',
}


def _post(url, body, headers, opener=None):
    data = json.dumps(body, separators=(',', ':')).encode('utf-8')
    req = urllib.request.Request(url, data=data, method='POST')
    for key, value in headers.items():
        req.add_header(key, value)
    open_ = opener or urllib.request.build_opener(
        urllib.request.HTTPSHandler(context=common.ssl_context()))
    try:
        with open_.open(req, timeout=30) as response:
            raw = response.read()
            return response.status, json.loads(raw.decode('utf-8') or '{}')
    except urllib.error.HTTPError as exc:
        raw = exc.read()
        try:
            payload = json.loads(raw.decode('utf-8') or '{}')
        except ValueError:
            payload = {'raw': raw[:200].decode('utf-8', 'replace')}
        return exc.code, payload


def _xerr(payload):
    value = payload.get('XErr') if isinstance(payload, dict) else None
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def _fail(stage, status, payload):
    xerr = _xerr(payload)
    code = XERR.get(xerr, 'xbox_ios_auth_failed')
    detail = '%s HTTP %s' % (stage, status)
    if xerr:
        detail += ' XErr %s' % xerr
    if isinstance(payload, dict) and payload.get('Message'):
        detail += ': ' + str(payload.get('Message'))[:200]
    raise CodedError(code, detail)


def user_token(access_token, opener=None):
    ticket = access_token if access_token[:2] in ('d=', 't=') else 'd=' + access_token
    status, payload = _post(USER_URL, {
        'RelyingParty': 'http://auth.xboxlive.com',
        'TokenType': 'JWT',
        'Properties': {
            'AuthMethod': 'RPS',
            'SiteName': 'user.auth.xboxlive.com',
            'RpsTicket': ticket,
        },
    }, {'Content-Type': 'application/json', 'Accept': 'application/json', 'x-xbl-contract-version': '1'}, opener)
    if status != 200 or not payload.get('Token'):
        if ticket.startswith('d=') and status in (400, 401) and not _xerr(payload):
            raw = access_token[2:] if access_token.startswith('d=') else access_token
            return user_token('t=' + raw, opener)
        _fail('user/authenticate', status, payload)
    return payload


def device_token(private_key, opener=None):
    body = {
        'RelyingParty': 'http://auth.xboxlive.com',
        'TokenType': 'JWT',
        'Properties': {
            'AuthMethod': 'ProofOfPossession',
            'Id': '{%s}' % uuid.uuid4(),
            # Connected Storage lets any device read saves, but only grants write locks (AcquireLock)
            # to Win32 / Xbox device tokens: an 'iOS' device token got HTTP 403, service code 2016,
            # "Access is denied due to platform restriction policies" on Send to Xbox.
            'DeviceType': 'Win32',
            'Version': '10.0.19041.0',
            'ProofKey': p256.jwk(private_key),
        },
    }
    raw = json.dumps(body, separators=(',', ':')).encode('utf-8')
    headers = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'x-xbl-contract-version': '1',
        'Signature': xal_sign.sign_request(private_key, method='POST', url=DEVICE_URL, body=raw, authorization=''),
    }
    status, payload = _post(DEVICE_URL, body, headers, opener)
    if status != 200 or not payload.get('Token'):
        _fail('device/authenticate', status, payload)
    return payload


def xsts_token(user, device, opener=None, relying_party='http://xboxlive.com'):
    props = {
        'SandboxId': 'RETAIL',
        'UserTokens': [user['Token']],
    }
    if device and device.get('Token'):
        props['DeviceToken'] = device['Token']
    status, payload = _post(XSTS_URL, {
        'RelyingParty': relying_party,
        'TokenType': 'JWT',
        'Properties': props,
    }, {'Content-Type': 'application/json', 'Accept': 'application/json', 'x-xbl-contract-version': '1'}, opener)
    if status != 200 or not payload.get('Token'):
        _fail('xsts/authorize', status, payload)
    claims = ((payload.get('DisplayClaims') or {}).get('xui') or [{}])[0]
    uhs = claims.get('uhs') or ''
    xuid = str(claims.get('xid') or '')
    gamertag = claims.get('gtg') or claims.get('mgt') or ''
    if not uhs or not xuid:
        raise CodedError('xbox_ios_auth_failed', 'xsts/authorize returned no user hash or XUID')
    payload['_uhs'] = uhs
    payload['_xuid'] = xuid
    payload['_gamertag'] = gamertag
    payload['_authorization'] = 'XBL3.0 x=%s;%s' % (uhs, payload['Token'])
    return payload


def authenticate(access_token, private_key, opener=None):
    user = user_token(access_token, opener)
    device = device_token(private_key, opener)
    xsts = xsts_token(user, device, opener)
    return {
        'user': user,
        'device': device,
        'xsts': xsts,
        'uhs': xsts['_uhs'],
        'xuid': xsts['_xuid'],
        'gamertag': xsts['_gamertag'],
        'authorization': xsts['_authorization'],
    }
