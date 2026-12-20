import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class ArchitectureTest(unittest.TestCase):
    def test_online_route(self):
        from scripts.dev_console import ROUTE
        for file, marker, description in ROUTE:
            with self.subTest(file=file):
                self.assertIn(marker, (ROOT / file).read_text(), description)
