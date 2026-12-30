import os
import re
import shutil
import subprocess
import tempfile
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
    def test_crimson_portrait(self):
        self.run_validator("crimson_portrait", "Crimson portrait passed")

    def test_cosmetic_navigation(self):
        self.run_validator("cosmetic_navigation", "Cosmetic navigation passed")

    def test_cosmic_hud(self):
        self.run_validator("cosmic_hud", "[cosmic HUD validate] board, objectives, controls and restoration passed")

    def test_tower_style(self):
        self.run_validator("tower_style", "Tower style passed", fps=120)

    def test_round_result(self):
        self.run_validator("round_result", "Round result return passed")

    def test_forge_undo(self):
        self.run_validator("forge_undo", "Forge undo passed", fps=120)

    def test_shared_hud(self):
        self.run_validator("infinite_shared_hud", "Shared HUD and release passed")

    def test_party_controls(self):
        self.run_validator("party_controls", "Party controls passed")

    def test_social_popup(self):
        self.run_validator("social_popup", "Social popup passed")

    def test_party_lobby(self):
        self.run_validator("party_lobby", "Party lobby passed")

    def test_race_motion(self):
        self.run_validator("race_motion", "Race motion passed")

    def test_draw_contract(self):
        self.run_validator("draw_contract", "Draw contract passed")

    def test_structure_size_guard(self):
        self.run_validator("structure_size_guard", "Structure size guard passed", fps=120)

    def test_infinite_mode_rules(self):
        self.run_validator("infinite_mode_rules", "Infinite mode rules passed")

    def test_shape_contacts_on_dynamic_foundation(self):
        self.run_validator("shape_contacts", "Shape contacts passed", fps=120)

    def test_catalog_contacts_on_dynamic_foundation(self):
        self.run_validator("shape_contacts", "Catalog contacts passed", fps=120,
                           extra_args=["--catalog"])

    def test_reported_drops_settle_with_shallow_contacts(self):
        self.run_validator("reported_drops", "Reported drops settled with shallow contacts", fps=120)

    def test_live_foundation_with_centered_drops(self):
        self.run_validator("live_base", "V2: 5 centered mixed drops on a stable dynamic Round platform foundation", fps=120)

    def test_release_velocity(self):
        self.run_validator("jolt_release", "Release velocity passed", fps=120)

    def test_shared_controlled_impact(self):
        # The impact fixture uses an in-memory client and does not contact a server.
        self.run_validator("arena", "Controlled collision passed", fps=120,
                           extra_args=["--rooms", "--impact"],
                           env_override={"STACKEM_URL": "http://127.0.0.1:1"})

    def test_account_menu(self):
        self.run_validator("account_menu", "Account menu passed")

    def test_friend_challenge(self):
        self.run_validator("friend_challenge", "Friend challenge codec passed")

    def test_challenge_invites(self):
        self.run_validator("challenge_invite", "Challenge invite flow passed")

    def test_infinite_diagnostics_and_recreation(self):
        self.run_validator("infinite_diagnostics", "Infinite diagnostics passed", fps=120)

    def test_forge_glue_and_spawn(self):
        self.run_validator("forge_glue_spawn", "Forge glue and spawn passed", fps=120)

    def test_glue_physics(self):
        self.run_validator("glue_physics", "Glue physics passed", fps=120)

    def test_infinite_powers_and_save(self):
        self.run_validator("infinite_powers", "Infinite powers passed", fps=120)

    def test_leaderboard_opens_from_click(self):
        self.run_validator("leaderboard_click", "Leaderboard click passed")

    def test_infinite_tools(self):
        self.run_validator("infinite_tools", "Infinite tools passed")

    def test_settle_credit(self):
        self.run_validator("settle_credit", "Settle credit passed", fps=120)

    def test_helix_probe(self):
        self.run_validator("helix_probe", "Helix probe passed", fps=120)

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
        output = self.run_validator("game_start", "Immediate start and quit passed")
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

    def run_validator(self, name, marker, fps=60, extra_args=None, env_override=None):
        self.fps = fps
        self.validator = f"scripts/validate_{name}.gd"
        engine = os.environ.get("GODOT", "godot")
        if not shutil.which(engine):
            self.skipTest("Godot unavailable")
        args = [engine, "--headless", "--fixed-fps", str(fps), "--path", ".", "--script", "res://" + self.validator]
        if name == "infinite_diagnostics":
            args += ["--", "--drop-diagnostics"]
        if extra_args:
            args += ["--", *extra_args]
        env = os.environ.copy()
        with tempfile.TemporaryDirectory(prefix="stackem-offline-") as profile:
            env.update(HOME=profile, XDG_DATA_HOME=profile, APPDATA=profile,
                       STACKEM_URL="http://127.0.0.1:1")
            env.update(env_override or {})
            result = subprocess.run(
                args,
                cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30,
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
