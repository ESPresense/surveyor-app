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
                  'ios': {'displayName': 'Surveyor'}}
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / 'Products/Applications/RTABMapApp.app'
            app.mkdir(parents=True)
            info = {'CFBundleIdentifier': 'com.espresense.surveyor',
                    'CFBundleName': 'Surveyor',
                    'CFBundleDisplayName': 'ESPresense Surveyor'}
            (app / 'Info.plist').write_bytes(plistlib.dumps(info))
            with self.assertRaisesRegex(ValueError, 'CFBundleName'):
                verify_names(directory, config)
            info['CFBundleName'] = 'ESPresense Surveyor'
            (app / 'Info.plist').write_bytes(plistlib.dumps(info))
            with self.assertRaisesRegex(ValueError, 'CFBundleDisplayName'):
                verify_names(directory, config)
            info['CFBundleDisplayName'] = 'Surveyor'
            (app / 'Info.plist').write_bytes(plistlib.dumps(info))
            with contextlib.redirect_stdout(io.StringIO()):
                verify_names(directory, config)
