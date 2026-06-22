import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
HUD = ROOT / "frontend" / "multiplayer" / "match_hud.gd"


class SamePiecesTeamsModeContractTest(unittest.TestCase):
    def test_server_builds_alternating_team_turn_order(self):
        source = RUNTIME.read_text()

        self.assertIn("build_team_turn_order", source)
        self.assertIn("team_turn_order", source)
        self.assertIn("current_team_id", source)
        self.assertIn('state.room.mode == "same_pieces_teams"', source)

    def test_manual_rooms_assign_balanced_teams(self):
        source = RUNTIME.read_text()

        self.assertIn("assign_balanced_team", source)
        self.assertIn("state.room.team_count", source)

    def test_team_winner_is_server_owned_and_persisted(self):
        source = RUNTIME.read_text()

        self.assertIn("winner_team_id", source)
        self.assertIn("finish_match", source)
        self.assertIn("state.players[winner_user_id]", source)

    def test_hud_presents_team_turn_and_result(self):
        source = HUD.read_text()

        self.assertIn("same_pieces_teams", source)
        self.assertIn("winner_team_id", source)
        self.assertIn("Your team", source)


if __name__ == "__main__":
    unittest.main()
