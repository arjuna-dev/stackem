from pathlib import Path
import unittest
from unittest.mock import patch


class WorkflowConfigTest(unittest.TestCase):
    def test_replay_has_extra_time_for_software_rendering(self):
        from scripts.gameplay import gameplay_timeout
        with patch.dict("os.environ", {"CI": "true"}):
            self.assertEqual(gameplay_timeout("replay"), 900)
            self.assertEqual(gameplay_timeout("rooms"), 360)
        with patch.dict("os.environ", {}, clear=True):
            self.assertEqual(gameplay_timeout("replay"), 360)

    def test_lua_test_runner_is_installed_before_tests(self):
        workflow = (Path(__file__).resolve().parents[1] / ".github/workflows/gameplay.yml").read_text()
        self.assertIn("astral-sh/setup-uv@", workflow)
        self.assertLess(workflow.index("astral-sh/setup-uv@"), workflow.index("Play campaign, Infinite, multiplayer and replays"))

if __name__ == "__main__":
    unittest.main()
