import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "leaderboards.lua"
CLIENT = ROOT / "backend" / "client" / "nakama_leaderboards.gd"
PANEL = ROOT / "frontend" / "leaderboard" / "leaderboard_panel.tscn"


class LeaderboardRuntimeContractTest(unittest.TestCase):
    def test_required_files_exist(self):
        self.assertTrue(RUNTIME.is_file())
        self.assertTrue(CLIENT.is_file())
        self.assertTrue(PANEL.is_file())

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


if __name__ == "__main__":
    unittest.main()
