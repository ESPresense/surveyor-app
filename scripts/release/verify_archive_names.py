"""Check final packaged app names, including Xcode-resolved Info.plist values."""
import json
from pathlib import Path
import plistlib
import subprocess
import sys


def verify_names(archive, config):
    apps = list((Path(archive) / 'Products/Applications').glob('*.app'))
    if len(apps) != 1:
        raise ValueError('Expected exactly one archived application')
    with (apps[0] / 'Info.plist').open('rb') as file:
        info = plistlib.load(file)
    expected = {
        'CFBundleIdentifier': config['appStore']['bundle'],
        'CFBundleName': config['ios']['bundleName'],
        'CFBundleDisplayName': config['ios']['displayName'],
    }
    if not 1 <= len(expected['CFBundleName']) <= 15:
        raise ValueError('CFBundleName must contain 1 to 15 characters')
    for key, value in expected.items():
        if info.get(key) != value:
            raise ValueError(f'{key}: expected {value!r}, got {info.get(key)!r}')
    print('Archived app names verified: ' + json.dumps(expected))


if __name__ == '__main__':
    config = json.loads(subprocess.check_output([
        'ruby', '-ryaml', '-rjson', '-e',
        'puts JSON.generate(YAML.safe_load(File.read("app.yaml")))'
    ], text=True))
    verify_names(sys.argv[1], config)
