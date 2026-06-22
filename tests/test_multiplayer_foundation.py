import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
SOCKET = ROOT / "backend" / "client" / "nakama_socket.gd"
LOBBY = ROOT / "frontend" / "multiplayer" / "lobby.tscn"


class MultiplayerFoundationContractTest(unittest.TestCase):
    def test_required_files_exist(self):
        self.assertTrue(RUNTIME.is_file())
        self.assertTrue(SOCKET.is_file())
        self.assertTrue(LOBBY.is_file())

    def test_runtime_exposes_room_rpcs_and_authoritative_handler(self):
        source = RUNTIME.read_text()

        self.assertIn('nk.register_rpc(create_room, "create_room")', source)
        self.assertIn('nk.register_rpc(list_rooms, "list_rooms")', source)
        self.assertIn('nk.match_create("rooms"', source)
        for callback in (
            "match_init",
            "match_join_attempt",
            "match_join",
            "match_leave",
            "match_loop",
            "match_terminate",
            "match_signal",
        ):
            self.assertIn(callback, source)

    def test_room_contract_supports_modes_teams_turns_and_tick_rates(self):
        source = RUNTIME.read_text()

        self.assertIn("tick_rate", source)
        self.assertIn("turn_time_sec", source)
        self.assertIn("max_players", source)
        self.assertIn("team_count", source)
        self.assertIn("asynchronous", source)
        self.assertIn("live_height", source)
        self.assertIn("same_pieces", source)

    def test_socket_supports_realtime_match_lifecycle(self):
        source = SOCKET.read_text()

        self.assertIn("/ws?token=", source)
        self.assertIn('"match_join"', source)
        self.assertIn('"match_leave"', source)
        self.assertIn('"match_data_send"', source)
        self.assertIn("WebSocketPeer", source)
        self.assertIn("Authorization", source)

    def test_lobby_has_host_refresh_and_room_list(self):
        source = LOBBY.read_text()

        self.assertIn('name="HostButton"', source)
        self.assertIn('name="RefreshButton"', source)
        self.assertIn('name="Rooms"', source)
        self.assertIn('name="Mode"', source)


if __name__ == "__main__":
    unittest.main()
