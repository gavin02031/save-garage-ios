"""The native iOS editor must send the same /api/patch money, ammo and stats shape as the web UI.

The web UI sends the balance read from the save as `value` and the chosen amount as `newValue`.
The first native editor put the chosen amount in `value` and omitted `newValue`, so /api/patch
refused the save with save_stale_item ("Save Stale Item").
"""
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'engine'))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import app                                                                          # noqa: E402
from test_platforms import money_jsav                                               # noqa: E402
from test_retry_decrypt import CONSOLE, make_download_session, write_decrypted_slot   # noqa: E402

SLOT = 'sdimg_SAVEDATASARC0015'


def ios_money_payload(slot, targets):
    """Shape EditorStore / MoneySectionView now sends: value is the loaded balance, newValue is the edit."""
    money = []
    for item in slot['items']:
        target = targets.get((item['inv'], item['idx'], item['kind']))
        if target is None:
            continue
        money.append({
            'inv': item['inv'],
            'idx': item['idx'],
            'kind': item['kind'],
            'value': item['value'],
            'newValue': target,
        })
    return {'money': money, 'ammo': [], 'stats': []}


def old_ios_money_payload(slot):
    """The broken shape: the chosen amount replaced value, and newValue was missing."""
    return {'money': [
        {'inv': item['inv'], 'idx': item['idx'], 'kind': item['kind'], 'value': item['max']}
        for item in slot['items']
    ], 'ammo': [], 'stats': []}


class IOSPatchPayloadTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.data = Path(self.tmp.name) / 'SaveGarage'
        sess = make_download_session(self.data, '20261226-120000', [(44, '22222222', 'Gavin', 'PPSA01547', [SLOT])])
        write_decrypted_slot(sess / 'dec' / SLOT, SLOT, money_jsav(cash=500), subtitle='Autosave')
        slot = app.read_slot(SLOT, sess / 'dec' / SLOT)
        self.ps = [
            patch.object(app, 'DATA', self.data), patch.object(app, 'make_room'), patch.object(app, 'normalize_allocation'),
            patch.object(app, 'need_room'), patch.object(app, 'stage'), patch.object(app, 'backup_ready', return_value=True),
            patch.object(app, 'run_tool'), patch.object(app.G, 'key', 'k', create=True),
            patch.dict(app.JOB, {'status': 'idle'}),
            patch.dict(app.STATE, {
                'console': CONSOLE, 'paired': True, 'session': str(sess), 'slots': [slot], 'skipped': [],
                'user': {'id': '22222222', 'name': 'Gavin'}, 'entryId': 44, 'title': 'PPSA01547',
                'selectionId': 'sel-ios', 'readyToUpload': False, 'localEdit': True, 'platform': None,
                'xboxCloudSession': None,
            }),
        ]
        for p in self.ps:
            p.start()

    def tearDown(self):
        for p in reversed(self.ps):
            p.stop()
        self.tmp.cleanup()

    def slot(self):
        return app.slot_by_file(SLOT)

    def test_old_ios_money_shape_is_save_stale_item(self):
        slot = self.slot()
        self.assertTrue(slot['items'])
        with self.assertRaises(app.Fail) as caught:
            app.job_patch(SLOT, app.patch_edits(old_ios_money_payload(slot)))
        self.assertEqual(caught.exception.code, 'save_stale_item')

    def test_ios_money_max_all_saves_and_a_second_save_succeeds(self):
        slot = self.slot()
        targets = {(i['inv'], i['idx'], i['kind']): i['max'] for i in slot['items'] if i['max'] != i['value']}
        self.assertTrue(targets, 'fixture should have money rows below their max')
        app.job_patch(SLOT, app.patch_edits(ios_money_payload(slot, targets)))
        after = self.slot()
        self.assertTrue(after['modified'])
        applied = {(c['inv'], c['idx']): c for c in after['applied']['money']}
        for item in slot['items']:
            key = (item['inv'], item['idx'], item['kind'])
            if key in targets:
                change = applied[(item['inv'], item['idx'])]
                self.assertEqual(change['value'], item['value'])
                self.assertEqual(change['newValue'], targets[key])

        # A later save is applied to the original bytes again, so value stays the original balance.
        cash = next(i for i in slot['items'] if i['kind'] == 'cash')
        second = ios_money_payload(slot, {(cash['inv'], cash['idx'], cash['kind']): 1234})
        app.job_patch(SLOT, app.patch_edits(second))
        final = self.slot()
        change = next(c for c in final['applied']['money'] if c['inv'] == cash['inv'] and c['idx'] == cash['idx'])
        self.assertEqual(change['value'], cash['value'])
        self.assertEqual(change['newValue'], 1234)

    def test_swift_editor_sends_original_value_and_new_value(self):
        core = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorCoreSections.swift').read_text(encoding='utf-8')
        self.assertIn('entry["value"] = orig', core)
        self.assertIn('entry["newValue"] = max(0, value)', core)
        self.assertIn('"newValue": value', core)
        stats = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorGarageWorldSections.swift').read_text(encoding='utf-8')
        self.assertIn('"newValue": Int(val.rounded())', stats)
        self.assertIn('"base": entry.intVal("base")', stats)
        all_stats = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorAdvancedSections.swift').read_text(encoding='utf-8')
        self.assertIn('"newValue": newVal.contains(".") ? num : Int(num)', all_stats)
        self.assertIn('"base": Self.intAt(bases, rowIdx)', all_stats)
        store = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorStore.swift').read_text(encoding='utf-8')
        self.assertIn('mergeRows', store)
        self.assertIn('applied.dictArray("money")', store)


if __name__ == '__main__':
    unittest.main()
