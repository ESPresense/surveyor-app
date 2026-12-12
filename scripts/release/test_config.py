import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


def yaml_file(path):
    return json.loads(subprocess.check_output([
        'ruby', '-ryaml', '-rjson', '-e',
        'puts JSON.generate(YAML.safe_load(File.read(ARGV[0])))', str(path)
    ], text=True))


class ReleaseConfigurationTests(unittest.TestCase):
    def test_registered_apple_identity_and_pinned_cli(self):
        config = yaml_file(ROOT / 'app.yaml')
        self.assertEqual(config['appStore'], {
            'name': 'ESPresense Surveyor', 'bundle': 'com.espresense.surveyor', 'appId': '6846175486'})
        self.assertEqual(config['ios']['deploymentTarget'], '17.0')
        self.assertEqual(config['ios']['bundleName'], 'ESP Surveyor')
        self.assertEqual(config['ios']['displayName'], 'ESPresense Surveyor')
        package = json.loads((ROOT / 'tools/release/package.json').read_text())
        lock = json.loads((ROOT / 'tools/release/package-lock.json').read_text())
        tool = lock['packages']['node_modules/@terastarlabs/release-tools']
        self.assertEqual(tool['resolved'], package['dependencies']['@terastarlabs/release-tools'])
        self.assertTrue(tool['integrity'].startswith('sha512-'))

    def test_alpha_label_produces_and_deployment_consumes(self):
        alpha = yaml_file(ROOT / '.crow/alpha.yaml')
        self.assertEqual(alpha['when'][0]['event'], ['pull_request', 'pull_request_edited'])
        self.assertIn('(^|,)alpha(,|$)', alpha['when'][0]['evaluate'])
        self.assertIn('release-tools deploy alpha', '\n'.join(alpha['steps'][0]['commands']))
        upload = yaml_file(ROOT / '.crow/testflight.yaml')
        self.assertEqual(upload['when'], [{'event': 'deployment', 'environment': 'alpha'}])
        self.assertEqual(upload['labels'], {'platform': 'darwin/arm64', 'xcode': 'true'})
        self.assertNotIn('environment', upload['steps'][0])
        self.assertIn('release-tools apple upload', '\n'.join(upload['steps'][-1]['commands']))
        validate = yaml_file(ROOT / '.crow/validate.yaml')
        self.assertTrue(all('environment' not in step for step in validate['steps']))
        self.assertNotIn('apple upload', json.dumps(validate))
        recovery = yaml_file(ROOT / '.crow/distribute.yaml')
        self.assertIn('!= "main"', recovery['when'][0]['evaluate'])

    def resolve(self, records, profile='apple-sign'):
        with tempfile.TemporaryDirectory() as folder:
            fixture = Path(folder) / 'records.json'
            fixture.write_text(json.dumps(records))
            binary = Path(folder) / 'bws'
            binary.write_text('#!/bin/sh\ncat "$SECRET_FIXTURE"\n')
            binary.chmod(0o700)
            env = {**os.environ, 'CI_REPO': 'ESPresense/surveyor-app',
                   'BWS_ACCESS_TOKEN': 'fixture-only-token', 'BWS_BIN': str(binary),
                   'SECRET_FIXTURE': str(fixture)}
            for key in ['GH_TOKEN', 'APPLE_TEAM_ID', 'ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_PRIVATE_KEY']:
                env.pop(key, None)
            return subprocess.run([
                sys.executable, str(ROOT / 'scripts/crow/with-secrets.py'), profile,
                sys.executable, '-c',
                'import os,json; print(json.dumps({k:os.environ.get(k) for k in '
                '["BWS_ACCESS_TOKEN","GH_TOKEN","APPLE_TEAM_ID","ASC_KEY_ID","ASC_ISSUER_ID","ASC_PRIVATE_KEY"]}))'
            ], env=env, capture_output=True, text=True)

    def test_signing_drops_bws_and_does_not_request_github_secret(self):
        keys = ['APPLE_TEAM_ID', 'ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_PRIVATE_KEY']
        result = self.resolve([{'key': key, 'value': 'fixture-'+key} for key in keys])
        self.assertEqual(result.returncode, 0, result.stderr)
        child = json.loads(result.stdout)
        self.assertIsNone(child['BWS_ACCESS_TOKEN'])
        self.assertIsNone(child['GH_TOKEN'])
        self.assertEqual(child['APPLE_TEAM_ID'], 'fixture-APPLE_TEAM_ID')

    def test_missing_and_ambiguous_credentials_never_execute_child(self):
        for records in [[], [{'key': 'APPLE_TEAM_ID', 'value': 'a'}, {'key': 'APPLE_TEAM_ID', 'value': 'b'}]]:
            result = self.resolve(records)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, '')
            self.assertNotIn('fixture-only-token', result.stderr)


if __name__ == '__main__':
    unittest.main()
