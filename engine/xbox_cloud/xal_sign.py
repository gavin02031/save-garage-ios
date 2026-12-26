# Save Garage iOS Xbox Live signer. GNU GPL v3; see LICENSE.
"""Xbox Live HTTP Signature header, policy version 1."""
from __future__ import annotations

import base64
import struct
import time
from urllib.parse import urlsplit

from . import p256

# Seconds between 1601-01-01 and 1970-01-01, in 100-nanosecond ticks.
_FILETIME_UNIX = 11644473600


def windows_filetime(now=None):
    now = time.time() if now is None else now
    return int((now + _FILETIME_UNIX) * 10_000_000)


def path_and_query(url):
    parts = urlsplit(url)
    path = parts.path or '/'
    return path + (('?' + parts.query) if parts.query else '')


def signature_payload(method, url, authorization, body, filetime):
    body = body or b''
    authorization = authorization or ''
    return (struct.pack('>IBQB', 1, 0, filetime, 0)
            + method.upper().encode('ascii') + b'\0'
            + path_and_query(url).encode('ascii') + b'\0'
            + authorization.encode('ascii') + b'\0'
            + body + b'\0')


def sign_request(private_key, *, method, url, body=b'', authorization='', now=None):
    filetime = windows_filetime(now)
    payload = signature_payload(method, url, authorization, body or b'', filetime)
    raw = p256.sign_raw(private_key, payload)
    return base64.b64encode(struct.pack('>IQ', 1, filetime) + raw).decode('ascii')
