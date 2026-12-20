import os
import re
import shutil
import subprocess
import unittest

from scripts.dev_console import ROOT


class RunnerTest(unittest.TestCase):
    def test_engine_error_overrides_success_line(self):
        with self.assertRaises(AssertionError):
            validate_output(0, "ERROR: failed assertion\nMode selection passed", "Mode selection passed")

    def test_missing_completion_is_a_failure(self):
        with self.assertRaises(AssertionError):
            validate_output(0, "", "Mode selection passed")


class GodotTest(unittest.TestCase):
    def test_replay_capture(self):
        self.run_validator("run_replay", "Replay capture passed")

    def test_connection_check(self):
        self.run_validator("connection", "Connection check passed")

    def test_mode_menu_lists_four_online_modes(self):
        self.run_validator("game_modes", "Mode selection passed")

    def test_google_and_steam_account_request_format(self):
        self.run_validator("nakama_auth", "[auth validate] Google and Steam automatic account creation contract passed")

    def test_room_join_isolation_error_and_reset(self):
        self.run_validator("arena_transport", "Arena transport passed")

    def test_infinite_support_and_progression_boundaries(self):
        self.run_validator("solo_boundaries", "Solo boundaries passed")

    def test_physical_drop_crosses_height_cap(self):
        self.run_validator("infinite_limits", "Score, ELITE, skip, repeat, exact cap and physical crossing passed at ")

    def run_validator(self, name, marker):
        self.validator = f"scripts/validate_{name}.gd"
        engine = os.environ.get("GODOT", "godot")
        if not shutil.which(engine):
            self.skipTest("Godot unavailable")
        result = subprocess.run(
            [engine, "--headless", "--fixed-fps", "60", "--path", ".", "--script", "res://" + self.validator],
            cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30,
        )
        self.observation = validate_output(result.returncode, result.stdout, marker)


def validate_output(code, output, marker):
    pattern = re.escape(marker)
    if marker.endswith(" at "):
        pattern += r"[0-9]+ cm"
    if not code and "ERROR:" not in output:
        for line in output.splitlines():
            if re.fullmatch(pattern, line):
                return line
    raise AssertionError(output[-2000:])
