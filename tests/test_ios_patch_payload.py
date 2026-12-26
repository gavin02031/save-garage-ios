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


class IOSPatchCategoryShapeTests(unittest.TestCase):
    """Other native editor categories must use the /api/patch shapes the engine accepts."""

    @classmethod
    def setUpClass(cls):
        cls.save = money_jsav(cash=500)
        cls.store = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorStore.swift').read_text(encoding='utf-8')

    def apply(self, edits):
        import savedit
        return savedit.apply(self.save, edits)

    def error_code(self, edits):
        try:
            self.apply(edits)
        except Exception as e:
            return str(e)
        return None

    def test_swift_normalizes_every_mismatched_category(self):
        for needle in (
            'normalizedWorld',
            'out["fog"] = "known"',
            'radio["unlock"] = "all"',
            'out["news"] = ["read": "all"]',
            'out["teleport"] = ["custom": custom]',
            'c["meter"] = "full"',
            'c["preset"] = look',
            'c["shape"] = shape',
            'out["awards"] = ["awards": "all"]',
            '"discovery": ["categories": "all"]',
            'safe.removeValue(forKey: "restore")',
            'carriedDict(applied, "world", world)',
            'carriedDict(applied, "garage", garage)',
            'carriedDict(applied, "guns", guns)',
        ):
            self.assertIn(needle, self.store, needle)

    def test_completion_toggle_true_is_bad_request_and_object_is_not(self):
        self.assertIn('bool', self.error_code({'completion': {'discovery': True}}) or '')
        self.assertNotIn('bool', self.error_code({'completion': {'discovery': {'categories': 'all'}}}) or '')

    def test_awards_all_true_is_bad_request_and_awards_all_is_not(self):
        self.assertEqual(self.error_code({'completion': {'awards': {'all': True}}}), 'bad_request')
        self.assertNotEqual(self.error_code({'completion': {'awards': {'awards': 'all'}}}), 'bad_request')

    def test_safehouse_restore_flag_is_bad_request_and_experimental_is_not(self):
        self.assertEqual(self.error_code({'restoreSafehouse': {'experimental': True, 'restore': True}}), 'bad_request')
        self.assertNotEqual(self.error_code({'restoreSafehouse': {'experimental': True}}), 'bad_request')

    def test_npc_look_key_is_rejected_and_preset_is_the_engine_key(self):
        import charlooks
        with self.assertRaises(Exception) as bad:
            charlooks._choice('lucia', {'look': 'vicki', 'parts': ['face']})
        self.assertIn('bad_request', str(bad.exception))
        kind = charlooks._choice('lucia', {'preset': 'vicki', 'parts': ['face']})
        self.assertTrue(kind)

    def test_body_slider_amounts_are_rejected_and_shape_kits_are_accepted(self):
        import charlooks
        with self.assertRaises(Exception) as bad:
            charlooks._choice('lucia', {'sliders': {'c3f0ff7d': 1}})
        self.assertIn('bad_request', str(bad.exception))
        kind = charlooks._choice('lucia', {'shape': {'c3f0ff7d': '2aa94b1d'}})
        self.assertTrue(kind)

    def test_world_fog_radio_news_teleport_native_shapes_are_rejected(self):
        import fog, radio, newsapp, teleport
        cases = [
            (fog.apply, {'reveal': True}, 'known'),
            (radio.apply, {'unlock': True}, {'unlock': 'all'}),
            (newsapp.apply, {'readAll': True}, {'read': 'all'}),
            (teleport.apply, {'x': 1, 'y': 2, 'z': 3}, {'custom': {'x': 1, 'y': 2, 'z': 3}}),
        ]
        for fn, bad, good in cases:
            with self.assertRaises(Exception, msg=repr(bad)):
                fn(self.save, bad)
            try:
                fn(self.save, good)
            except Exception as e:
                self.assertNotEqual(str(e), 'bad_request', repr(good))

    def test_garage_plate_keeps_from_and_key(self):
        garage = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorGarageWorldSections.swift').read_text(encoding='utf-8')
        self.assertIn('["key": key, "from": from, "to": to]', garage)
        self.assertIn('car.str("key", default: car.str("id"))', garage)

    def test_consumables_and_missing_ammo_use_character_lists(self):
        core = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorCoreSections.swift').read_text(encoding='utf-8')
        self.assertIn('store.drafts.consumables[selectedChar] = list', core)
        self.assertIn('ma[selectedChar] = missingAmmo.map', core)
        wardrobe = (ROOT / 'ios' / 'SaveGarageLeonida' / 'EditorCharacterSections.swift').read_text(encoding='utf-8')
        self.assertIn('["owner": selectedChar, "item": iid]', wardrobe)
