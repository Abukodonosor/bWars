"""docs/UNIT_ROSTER.md unit tables must match data/ (regenerate with tools/roster_doc.py)."""
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class RosterDocTest(unittest.TestCase):
    def test_tables_match_data(self) -> None:
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "roster_doc.py"), "--check"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
