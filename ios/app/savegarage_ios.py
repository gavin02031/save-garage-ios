# Save Garage for iPhone and iPad: start the real engine inside the app sandbox.
# The Swift host sets SAVEGARAGE_* before this module is imported.
import os
import sys
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parent
for path in (ROOT / 'engine', ROOT / 'engine' / 'workers', ROOT / 'vendor', ROOT):
    text = str(path)
    if text not in sys.path:
        sys.path.insert(0, text)


def configure_ssl_certs(root=ROOT):
    """Point embedded Python's OpenSSL at the bundled root CA file when present."""
    cert = Path(root) / 'cacert.pem'
    if cert.is_file():
        cert_str = str(cert)
        os.environ.setdefault('SSL_CERT_FILE', cert_str)
        os.environ.setdefault('REQUESTS_CA_BUNDLE', cert_str)
        return cert_str
    return os.environ.get('SSL_CERT_FILE')


configure_ssl_certs()

os.environ.setdefault('SAVEGARAGE_INPROC', '1')
os.environ.setdefault('SAVEGARAGE_HTTP', 'python')
os.environ.setdefault('SAVEGARAGE_NETIFS', '1')
os.environ.setdefault('SAVEGARAGE_NO_BROWSER', '1')
os.environ.setdefault('SAVEGARAGE_SHELL', 'ios/1.69.1')
os.environ.setdefault('PYTHONDONTWRITEBYTECODE', '1')

_thread = None
_error = None


def start():
    """Import the engine and serve the UI on the port the host chose. Safe to call twice."""
    global _thread, _error
    if _thread and _thread.is_alive():
        return True
    configure_ssl_certs()
    data = Path(os.environ['SAVEGARAGE_DATA'])
    data.mkdir(parents=True, exist_ok=True)
    try:
        import stdfds
        stdfds.repair()
    except Exception:
        pass
    import app

    def run():
        global _error
        try:
            app.main()
        except Exception as exc:
            _error = repr(exc)
            raise

    _thread = threading.Thread(target=run, name='savegarage-engine', daemon=True)
    _thread.start()
    return True


def last_error():
    return _error
