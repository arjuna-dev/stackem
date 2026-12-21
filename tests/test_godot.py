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
    def test_round_faces_settle_on_floor(self):
        self.run_validator("spool", "Round faces settled")

    def test_infinite_contact_save_resume_loss_and_controls(self):
        self.run_validator("infinite_live", "Live validation finished")

    def test_campaign_menu_launches_each_level(self):
        self.run_validator("campaign_level_menu", "All terrain levels launch directly")

    def test_campaign_physics_and_results(self):
        self.run_validator("campaign_prototypes", "All campaign wins and missed drop passed", fps=120)

    def test_campaign_win_and_loss_results(self):
        self.run_validator("campaign_results", "Campaign results passed")

    def test_navigation_and_terrain(self):
        self.run_validator("terrain", "Campaign navigation and negative cases finished", fps=120)

    def test_experimental_pieces(self):
        self.run_validator("architecture", "Architecture generation passed")

    def test_game_start_and_quit(self):
        output = self.run_validator("game_start", "Countdown and quit passed")
        self.assertIn("Infinite V1 | Pieces 7 | Height 12.34 m", output)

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

    def run_validator(self, name, marker, fps=60):
        self.fps = fps
        self.validator = f"scripts/validate_{name}.gd"
        engine = os.environ.get("GODOT", "godot")
        if not shutil.which(engine):
            self.skipTest("Godot unavailable")
        result = subprocess.run(
            [engine, "--headless", "--fixed-fps", str(fps), "--path", ".", "--script", "res://" + self.validator],
            cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30,
        )
        self.observation = validate_output(result.returncode, result.stdout, marker)
        return result.stdout


def validate_output(code, output, marker):
    pattern = re.escape(marker)
    if marker.endswith(" at "):
        pattern += r"[0-9]+ cm"
    if not code and "ERROR:" not in output:
        for line in output.splitlines():
            if re.fullmatch(pattern, line):
                return line
    raise AssertionError(output[-2000:])
