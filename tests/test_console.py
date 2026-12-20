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
