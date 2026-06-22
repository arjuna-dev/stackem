import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
SOCKET = ROOT / "backend" / "client" / "nakama_socket.gd"
LOBBY = ROOT / "frontend" / "multiplayer" / "lobby.tscn"


class MatchmakingContractTest(unittest.TestCase):
    def test_server_registers_matchmaker_callback_and_creates_room(self):
        source = RUNTIME.read_text()

        self.assertIn("nk.register_matchmaker_matched", source)
        self.assertIn("matchmaker_matched", source)
        self.assertIn('nk.match_create("rooms"', source)
        self.assertIn("entries[1].properties", source)

    def test_match_properties_cover_mode_timing_team_and_skill(self):
        source = RUNTIME.read_text()

        self.assertIn("mode", source)
        self.assertIn("timing", source)
        self.assertIn("team_preference", source)
        self.assertIn("skill", source)
        self.assertIn("matchmade", source)

    def test_socket_supports_queue_cancel_ticket_and_matched(self):
        source = SOCKET.read_text()

        self.assertIn('"matchmaker_add"', source)
        self.assertIn('"matchmaker_remove"', source)
        self.assertIn('"matchmaker_ticket"', source)
        self.assertIn('"matchmaker_matched"', source)
        self.assertIn("string_properties", source)
        self.assertIn("numeric_properties", source)

    def test_lobby_exposes_matchmaking_preferences(self):
        source = LOBBY.read_text()

        for node_name in (
            "FindMatchButton",
            "CancelMatchmakingButton",
            "MatchMode",
            "Timing",
            "TeamPreference",
            "Skill",
        ):
            self.assertIn(f'name="{node_name}"', source)


if __name__ == "__main__":
    unittest.main()
