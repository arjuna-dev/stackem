import json
import unittest
from pathlib import Path


class Foundation(unittest.TestCase):
    def test_mode_isolation(self):
        rules = json.loads((Path(__file__).parents[1] / "mode_rules.json").read_text())
        modes = rules["modes"]
        self.assertEqual(len(modes), 8)
        self.assertEqual(sum(m["online"] for m in modes.values()), 5)
        for key, mode in modes.items():
            self.assertEqual(mode["powers"], ["glue", "lock"] if key.endswith("forge") else [])
            self.assertEqual(mode["optional_retirement"], key.endswith(("rise", "forge")))
        self.assertEqual(modes["sky_race"]["seconds"], 60)
        self.assertEqual(modes["stack_sprint"]["seconds"], 180)
