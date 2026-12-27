"""Verify release checks without uploading an app or accessing certificates."""
from pathlib import Path
import os
import subprocess
import tempfile
import unittest


class NotarizationChecks(unittest.TestCase):
    def test_nested_signature_preflight(self):
        source = (Path(__file__).resolve().parents[1] / "notarize-app.sh").read_text()
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            app = root / "Example.app"
            (app / "Contents/Helpers").mkdir(parents=True)
            fake = root / "codesign"
            fake.write_text("""#!/bin/bash
if [[ "$1" == --verify ]]; then exit 0; fi
team=ABCDEF1234
flags='flags=0x10000(runtime)'
timestamp=Timestamp=now
authority='Authority=Developer ID Application: Example'
if [[ "$3" == */Helpers/* ]]; then
  case "$DEFECT" in
    team) team=OTHER12345 ;;
    runtime) flags=adhoc ;;
    timestamp) timestamp='' ;;
    certificate) authority='Authority=Apple Development: Example' ;;
  esac
fi
echo "TeamIdentifier=$team"
echo "$flags"
echo "$timestamp"
echo "$authority"
""")
            fake.chmod(0o755)
            script = root / "preflight.sh"
            script.write_text(source.split('STAGING_ROOT=', 1)[0].replace('/usr/bin/codesign', '"$FAKE_CODESIGN"'))
            for defect in ['', 'team', 'runtime', 'timestamp', 'certificate']:
                with self.subTest(defect=defect):
                    result = subprocess.run(['/bin/bash', script, 'fixture', app],
                        env=dict(os.environ, DEFECT=defect, FAKE_CODESIGN=str(fake)),
                        capture_output=True, text=True)
                    self.assertEqual(result.returncode == 0, not defect, result.stderr)


if __name__ == "__main__":
    unittest.main()
