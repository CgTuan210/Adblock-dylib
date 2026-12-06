"""Test shell orchestration using fake Xcode tools, not an SDK build."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from test_verify_macho import fixture

ROOT = Path(__file__).resolve().parents[1]


class BuildScriptTests(unittest.TestCase):
    def test_publish_and_fail_closed(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / 'scripts').mkdir()
            (root / 'bin').mkdir()
            for name in ('build.sh', 'verify_macho.py'):
                shutil.copyfile(ROOT / 'scripts' / name, root / 'scripts' / name)
            (root / 'fixture').write_bytes(fixture())
            (root / 'bad_fixture').write_bytes(fixture(platform=7))
            tools = {
                'xcodebuild': '#!/bin/sh\nprintf "Xcode mock\\n"\n',
                'xcrun': '''#!/bin/bash
set -eu
case "$1" in
  --sdk)
    if [[ "$3" == --show-sdk-path ]]; then echo /mock/sdk; exit 0; fi
    [[ "$3" == clang ]]
    while [[ "$1" != -o ]]; do shift; done
    cp "$AB_FIXTURE" "$2" ;;
  lipo)
    [[ $# == 4 && -f "$2" && "$3" == -verify_arch && "$4" == arm64 ]] ;;
  otool|vtool) echo "Mock diagnostic: deliberately not Xcode text" ;;
  *) exit 1 ;;
esac
''',
            }
            for name, body in tools.items():
                path = root / 'bin' / name
                path.write_text(body)
                path.chmod(0o755)
            env = dict(os.environ, PATH=str(root / 'bin') + os.pathsep + os.environ['PATH'])
            for name, expected in (('fixture', True), ('bad_fixture', False)):
                env['AB_FIXTURE'] = str(root / name)
                result = subprocess.run(['bash', 'scripts/build.sh'], cwd=root, env=env,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, expected, result.stdout + result.stderr)
                for artifact in ('AdBlock.dylib', 'AdBlock.dylib.sha256', 'inspection.txt'):
                    self.assertEqual((root / 'build' / artifact).exists(), expected)
                self.assertFalse(list((root / 'build').glob('.stage.*')))


if __name__ == '__main__':
    unittest.main()
