"""Send to Xbox must reconnect a restored download before upload or restore."""
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'engine'))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import app
from xbox_cloud.common import ToolError
from xbox_cloud.controller import Controller


class IOSXboxUploadReconnectTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.data = Path(self.tmp.name)
        self.patches = []
        from unittest.mock import patch
        self.patches.append(patch.object(app, 'DATA', self.data))
        for p in self.patches:
            p.start()
        self.controller = Controller(app)

    def tearDown(self):
        for p in reversed(self.patches):
            p.stop()
        self.tmp.cleanup()

    def test_upload_without_storage_is_xbox_not_connected(self):
        self.assertIsNone(self.controller.storage)
        with self.assertRaises(ToolError) as caught:
            self.controller.upload()
        self.assertEqual(str(caught.exception), 'xbox_not_connected')

    def test_restore_without_storage_is_xbox_not_connected(self):
        with self.assertRaises(ToolError) as caught:
            self.controller.upload(True)
        self.assertEqual(str(caught.exception), 'xbox_not_connected')

    def test_upload_and_restore_require_confirmation(self):
        source = (ROOT / 'engine' / 'xbox_cloud' / 'controller.py').read_text(encoding='utf-8')
        self.assertIn("if action in ('upload', 'restore', 'putback') and body.get('confirmed') is not True:", source)
        self.assertIn("'upload': self.upload, 'restore': lambda: self.upload(True)", source)

    def test_swift_reconnects_before_send_and_restore(self):
        store = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorStore.swift').read_text(encoding='utf-8')
        self.assertIn('ensureXboxCloudConnected', store)
        self.assertIn('/api/xbox-cloud/signin', store)
        self.assertIn('/api/xbox-cloud/confirm', store)
        self.assertIn('xbox_not_connected', store)
        self.assertIn('if !drafts.isEmpty', store)
        send = store[store.index('func xboxSendToCloud'):store.index('func xboxRestoreBackup')]
        self.assertIn('ensureXboxCloudConnected', send)
        self.assertIn('saveEdits', send)
        restore = store[store.index('func xboxRestoreBackup'):store.index('func loadXboxBackups')]
        self.assertIn('ensureXboxCloudConnected', restore)
        native = (ROOT / 'ios' / 'SaveGarageLeonida' / 'NativeEditorView.swift').read_text(encoding='utf-8')
        library = (ROOT / 'ios' / 'SaveGarageLeonida' / 'SaveLibraryView.swift').read_text(encoding='utf-8')
        cloud = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorView.swift').read_text(encoding='utf-8')
        for text in (native, library, cloud):
            self.assertIn('xboxSendToCloud', text)
        self.assertIn('xboxRestoreBackup', cloud)

    def test_engine_restart_restores_xbox_token(self):
        app_swift = (ROOT / 'ios' / 'SaveGarageLeonida' / 'SaveGarageApp.swift').read_text(encoding='utf-8')
        self.assertIn('let restarted = await engine.resume()', app_swift)
        self.assertIn('await xbox.restore(engine: engine)', app_swift)

    def test_ios_broker_uses_ssl_context_for_cloud_requests(self):
        broker = (ROOT / 'engine' / 'xbox_cloud' / 'ios_broker.py').read_text(encoding='utf-8')
        self.assertIn('common.ssl_context()', broker)
        self.assertIn("method=method", broker)
