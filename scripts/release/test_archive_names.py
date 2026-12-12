import contextlib
import io
from pathlib import Path
import plistlib
import tempfile
import unittest
from verify_archive_names import verify_names


class ArchiveNamesTests(unittest.TestCase):
    def test_packaged_identity_and_requested_home_screen_name(self):
        config = {'appStore': {'bundle': 'com.espresense.surveyor',
                              'name': 'ESPresense Surveyor'},
                  'ios': {'displayName': 'ESPresense Surveyor', 'bundleName': 'ESP Surveyor'}}
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / 'Products/Applications/RTABMapApp.app'
            app.mkdir(parents=True)
            info = {'CFBundleIdentifier': 'com.espresense.surveyor',
                    'CFBundleName': 'Surveyor',
                    'CFBundleDisplayName': 'Surveyor'}
            (app / 'Info.plist').write_bytes(plistlib.dumps(info))
            with self.assertRaisesRegex(ValueError, 'CFBundleName'):
                verify_names(directory, config)
            info['CFBundleName'] = 'ESP Surveyor'
            (app / 'Info.plist').write_bytes(plistlib.dumps(info))
            with self.assertRaisesRegex(ValueError, 'CFBundleDisplayName'):
                verify_names(directory, config)
            info['CFBundleDisplayName'] = 'ESPresense Surveyor'
            (app / 'Info.plist').write_bytes(plistlib.dumps(info))
            with contextlib.redirect_stdout(io.StringIO()):
                verify_names(directory, config)

    def test_rejects_oversized_bundle_name_even_when_plist_matches(self):
        config = {'appStore': {'bundle': 'com.espresense.surveyor'},
                  'ios': {'bundleName': 'ESPresense Surveyor', 'displayName': 'Surveyor'}}
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / 'Products/Applications/RTABMapApp.app'
            app.mkdir(parents=True)
            (app / 'Info.plist').write_bytes(plistlib.dumps({
                'CFBundleIdentifier': 'com.espresense.surveyor',
                'CFBundleName': 'ESPresense Surveyor', 'CFBundleDisplayName': 'Surveyor'}))
            with self.assertRaisesRegex(ValueError, '1 to 15 characters'):
                verify_names(directory, config)
