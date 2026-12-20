import io
import json
import unittest

from scripts.dev_console import Evidence


class ConsoleTest(unittest.TestCase):
    def test_failure_and_skip_hide_private_messages(self):
        class Fixture(unittest.TestCase):
            def test_failure(self):
                self.fail("private fixture value")

            def test_skip(self):
                self.skipTest("private fixture value")

        suite = unittest.defaultTestLoader.loadTestsFromTestCase(Fixture)
        result = unittest.TextTestRunner(stream=io.StringIO(), resultclass=Evidence).run(suite)
        self.assertEqual(["Failed", "Skipped"], [r["status"] for r in result.rows])
        self.assertNotIn("private fixture value", json.dumps(result.rows))
        self.assertIn("AssertionError", result.rows[0]["detail"])

    def test_missing_engine_cannot_pass_gameplay_gate(self):
        from scripts.dev_console import passed
        self.assertFalse(passed([{"status": "Skipped"}]))
        self.assertFalse(passed([{"status": "Passed"}, {"status": "Failed"}]))
        self.assertFalse(passed([]))
        self.assertTrue(passed([{"status": "Passed"}]))

    def test_room_suite_requires_all_player_counts(self):
        from scripts.gameplay import ROOM_MARKERS, failure_reason
        complete = "\n".join(ROOM_MARKERS)
        self.assertEqual("", failure_reason(0, complete, ROOM_MARKERS))
        partial = complete.replace("PASS Godot pieces with 4 clients", "")
        self.assertIn("4 clients", failure_reason(0, partial, ROOM_MARKERS))
        self.assertTrue(failure_reason(0, "SCRIPT ERROR: Invalid call\n" + complete, ROOM_MARKERS))
        self.assertTrue(failure_reason(1, complete, ROOM_MARKERS))
