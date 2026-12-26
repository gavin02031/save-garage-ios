# Save Garage iOS Xbox Live signer. GNU GPL v3; see LICENSE.
"""ECDSA P-256 for Xbox Live request signatures, without a native crypto wheel.

iOS cannot load the cryptography package's extension. This module does P-256
key generation, JWK export and SHA-256 ECDSA (raw r||s) in pure Python."""
from __future__ import annotations

import hashlib
import hmac
import secrets

P = 0xFFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF
A = P - 3
B = 0x5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B
N = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551
GX = 0x6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296
GY = 0x4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5


def _inv(x, m):
    return pow(x, -1, m)


def _add(p, q):
    if p is None:
        return q
    if q is None:
        return p
    x1, y1 = p
    x2, y2 = q
    if x1 == x2 and (y1 + y2) % P == 0:
        return None
    if p == q:
        s = (3 * x1 * x1 + A) * _inv(2 * y1 % P, P) % P
    else:
        s = (y2 - y1) * _inv((x2 - x1) % P, P) % P
    x3 = (s * s - x1 - x2) % P
    y3 = (s * (x1 - x3) - y1) % P
    return x3, y3


def _mul(k, point=(GX, GY)):
    result = None
    addend = point
    while k:
        if k & 1:
            result = _add(result, addend)
        addend = _add(addend, addend)
        k >>= 1
    return result


def generate_private():
    while True:
        d = secrets.randbelow(N - 1) + 1
        if 1 <= d < N:
            return d


def public_point(d):
    point = _mul(d)
    if point is None:
        raise ValueError('invalid P-256 private key')
    return point


def _b64url(raw):
    import base64
    return base64.urlsafe_b64encode(raw).decode('ascii').rstrip('=')


def jwk(d):
    x, y = public_point(d)
    return {'kty': 'EC', 'alg': 'ES256', 'crv': 'P-256', 'use': 'sig',
            'x': _b64url(x.to_bytes(32, 'big')), 'y': _b64url(y.to_bytes(32, 'big'))}


def _rfc6979_k(d, digest):
    v = b'\x01' * 32
    k = b'\x00' * 32
    priv = d.to_bytes(32, 'big')
    k = hmac.new(k, v + b'\x00' + priv + digest, hashlib.sha256).digest()
    v = hmac.new(k, v, hashlib.sha256).digest()
    k = hmac.new(k, v + b'\x01' + priv + digest, hashlib.sha256).digest()
    v = hmac.new(k, v, hashlib.sha256).digest()
    while True:
        v = hmac.new(k, v, hashlib.sha256).digest()
        candidate = int.from_bytes(v, 'big')
        if 1 <= candidate < N:
            return candidate
        k = hmac.new(k, v + b'\x00', hashlib.sha256).digest()
        v = hmac.new(k, v, hashlib.sha256).digest()


def sign_raw(d, message):
    """SHA-256 ECDSA over message, returning 64-byte r||s."""
    digest = hashlib.sha256(message).digest()
    z = int.from_bytes(digest, 'big')
    while True:
        k = _rfc6979_k(d, digest)
        point = _mul(k)
        if point is None:
            continue
        r = point[0] % N
        if r == 0:
            continue
        s = (_inv(k, N) * (z + r * d)) % N
        if s == 0:
            continue
        if s > N // 2:
            s = N - s
        return r.to_bytes(32, 'big') + s.to_bytes(32, 'big')


def private_to_bytes(d):
    return d.to_bytes(32, 'big')


def private_from_bytes(raw):
    d = int.from_bytes(raw, 'big')
    if not 1 <= d < N:
        raise ValueError('invalid P-256 private key')
    return d
