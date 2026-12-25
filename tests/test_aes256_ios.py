"""Pure-Python AES-256-CTR matches cryptography, and xboxsave uses it when cryptography is missing."""
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / 'engine')]
import aes256
import xboxsave


class Aes256Tests(unittest.TestCase):
    def test_nist_aes256_block(self):
        # FIPS-197 C.3 AES-256 known answer
        key = bytes.fromhex('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f')
        plain = bytes.fromhex('00112233445566778899aabbccddeeff')
        expect = bytes.fromhex('8ea2b7ca516745bfeafc49904b496089')
        self.assertEqual(aes256.encrypt_block(aes256._expand(key), plain), expect)

    def test_ctr_matches_cryptography(self):
        from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
        key = bytes(range(32))
        counter = bytes(range(16))
        data = bytes(range(256)) * 3 + b'xyz'
        c = Cipher(algorithms.AES(key), modes.CTR(counter)).encryptor()
        want = c.update(data) + c.finalize()
        self.assertEqual(aes256.ctr_crypt(key, counter, data), want)
        self.assertEqual(aes256.ctr_crypt(key, counter, want), data)

    def test_xboxsave_falls_back_without_cryptography(self):
        keys = xboxsave.Keys(bytes(range(32)), bytes(range(16)), b'\x00' * 32, b'\x00' * 32)
        data = b'leonida-save-bytes-0123456789abcd'
        with patch.dict(sys.modules, {'cryptography': None, 'cryptography.hazmat': None,
                                      'cryptography.hazmat.primitives': None,
                                      'cryptography.hazmat.primitives.ciphers': None}):
            # ImportError path: pretend the package is absent
            import builtins
            real = builtins.__import__

            def fake(name, *a, **k):
                if name.startswith('cryptography'):
                    raise ImportError('no cryptography')
                return real(name, *a, **k)

            with patch('builtins.__import__', fake):
                got = xboxsave.ctr_crypt(keys, data)
        self.assertEqual(got, aes256.ctr_crypt(keys.key, keys.counter, data))


if __name__ == '__main__':
    unittest.main()
