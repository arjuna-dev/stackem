import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "leaderboards.lua"
CLIENT = ROOT / "backend" / "client" / "nakama_leaderboards.gd"
PANEL = ROOT / "frontend" / "leaderboard" / "leaderboard_panel.tscn"
PANEL_SCRIPT = ROOT / "frontend" / "leaderboard" / "leaderboard_panel.gd"
GAME_MODES = ROOT / "game_modes.gd"


class LeaderboardRuntimeContractTest(unittest.TestCase):
    def test_required_files_exist(self):
        self.assertTrue(RUNTIME.is_file())
        self.assertTrue(CLIENT.is_file())
        self.assertTrue(PANEL.is_file())
        self.assertTrue(PANEL_SCRIPT.is_file())
        self.assertTrue(GAME_MODES.is_file())

    def test_campaign_board_is_authoritative_and_ranked(self):
        source = RUNTIME.read_text()

        self.assertIn('"campaign_global_v1"', source)
        self.assertIn("nk.leaderboard_create", source)
        self.assertIn("true", source)
        self.assertIn('"desc"', source)
        self.assertIn('"best"', source)
        self.assertIn("enable_ranks", source)

    def test_score_is_written_only_by_authoritative_match_runtime(self):
        leaderboard_source = RUNTIME.read_text()
        room_source = (ROOT / "backend" / "modules" / "rooms.lua").read_text()

        self.assertNotIn("submit_campaign_score", leaderboard_source)
        self.assertIn("record_campaign_result", room_source)
        self.assertIn("leaderboard_record_write", room_source)
        self.assertIn('source = "authoritative_match"', room_source)

    def test_only_leaderboard_read_rpc_is_registered(self):
        source = RUNTIME.read_text()

        self.assertNotIn('nk.register_rpc(submit_campaign_score, "submit_campaign_score")', source)
        self.assertIn('nk.register_rpc(list_campaign_leaderboard, "list_campaign_leaderboard")', source)

    def test_client_uses_authenticated_read_endpoint(self):
        source = CLIENT.read_text()

        self.assertNotIn('"submit_campaign_score"', source)
        self.assertIn('"list_campaign_leaderboard"', source)
        self.assertIn("/v2/rpc/%s?unwrap=true", source)
        self.assertIn("Authorization: Bearer", source)

    def test_frontend_exposes_scoped_leaderboard_architecture(self):
        client = CLIENT.read_text()
        panel = PANEL.read_text()
        panel_script = PANEL_SCRIPT.read_text()
        modes = GAME_MODES.read_text()

        self.assertIn('default_scope = "campaign_global_v1"', client)
        self.assertIn("func list_leaderboard", client)
        self.assertIn('scope != "campaign_global_v1"', client)
        self.assertIn('"infinite_rules2_v1"', panel_script)
        for view in ["Personal", "World", "Friends"]:
            self.assertIn(view, panel_script)
        self.assertIn('client.list_scores', panel_script)
        self.assertIn('arena.config.get_value', panel_script)
        self.assertIn('require("social").ids(context.user_id)', RUNTIME.read_text())
        for field in ["pieces", "elapsed_ms", "powers", "played_at"]:
            self.assertIn(field, RUNTIME.read_text())
        self.assertIn("Challenge a friend with these pieces", panel_script)
        self.assertIn('anchor_bottom = 1.0', panel)
        self.assertIn('FREE_STACK_25D = "free_stack_25d"', modes)
        self.assertIn('"leaderboard_scope": "local_25d_stack"', modes)
        self.assertIn('[node name="Scope" type="OptionButton"', panel)


if __name__ == "__main__":
    unittest.main()
