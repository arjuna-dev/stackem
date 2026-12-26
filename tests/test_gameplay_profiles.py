import tempfile
import unittest
from pathlib import Path

from scripts import gameplay


class ClockProfileTest(unittest.TestCase):
    def test_parallel_clocks_use_distinct_engine_profiles(self):
        with tempfile.TemporaryDirectory() as tmp:
            game = Path(tmp) / "game"
            game.mkdir()
            (game / "override.cfg").write_text('config/custom_user_dir_name="shared"')
            (game / ".godot").mkdir()
            (game / ".godot" / "imported.cache").write_text("imported")
            profiles = set()
            for count in (2, 3, 4):
                folder, env = gameplay.clock_project(game, {"STACKEM_TEST_PROFILE": "shared"}, count)
                profile = env["STACKEM_TEST_PROFILE"]
                self.assertIn(f'config/custom_user_dir_name="{profile}"', (folder / "override.cfg").read_text())
                self.assertEqual("imported", (folder / ".godot" / "imported.cache").read_text())
                profiles.add(profile)
            self.assertNotIn("shared", profiles)
            self.assertEqual(3, len(profiles))
            self.assertEqual('config/custom_user_dir_name="shared"', (game / "override.cfg").read_text())
