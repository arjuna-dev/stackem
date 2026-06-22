import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
SOCKET = ROOT / "backend" / "client" / "nakama_socket.gd"
LOBBY = ROOT / "frontend" / "multiplayer" / "lobby.tscn"


class PartyMatchmakingContractTest(unittest.TestCase):
    def test_server_maps_matched_parties_to_teams(self):
        source = RUNTIME.read_text()

        self.assertIn("party_id", source)
        self.assertIn("team_assignments", source)
        self.assertIn("party_teams", source)
        self.assertIn("state.room.team_assignments", source)

    def test_socket_supports_party_lifecycle_and_matchmaking(self):
        source = SOCKET.read_text()

        for envelope in (
            "party_create",
            "party_join",
            "party_leave",
            "party_matchmaker_add",
            "party_matchmaker_remove",
            "party_matchmaker_ticket",
            "party_presence_event",
        ):
            self.assertIn(f'"{envelope}"', source)

    def test_lobby_has_party_controls(self):
        source = LOBBY.read_text()

        for node_name in (
            "CreatePartyButton",
            "JoinPartyButton",
            "PartyId",
            "LeavePartyButton",
            "FindTeamMatchButton",
            "CancelTeamMatchButton",
        ):
            self.assertIn(f'name="{node_name}"', source)


if __name__ == "__main__":
    unittest.main()
