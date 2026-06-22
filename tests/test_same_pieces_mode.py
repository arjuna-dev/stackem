import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
GAME = ROOT / "main.gd"
CONTROLLER = ROOT / "frontend" / "multiplayer" / "same_pieces_controller.gd"
HUD = ROOT / "frontend" / "multiplayer" / "match_hud.tscn"


class SamePiecesModeContractTest(unittest.TestCase):
    def test_required_files_exist(self):
        self.assertTrue(CONTROLLER.is_file())
        self.assertTrue(HUD.is_file())

    def test_server_owns_turn_sequence_and_deadline(self):
        source = RUNTIME.read_text()

        self.assertIn("player_order", source)
        self.assertIn("piece_index", source)
        self.assertIn("turn_deadline_ms", source)
        self.assertIn("advance_turn", source)
        self.assertIn("message.sender.user_id == state.turn_user_id", source)
        self.assertIn("state.phase = \"playing\"", source)
        self.assertIn("state.phase = \"finished\"", source)

    def test_server_validates_and_broadcasts_drop_actions(self):
        source = RUNTIME.read_text()

        self.assertIn("OP_DROP", source)
        self.assertIn("payload.piece_index == state.piece_index", source)
        self.assertIn("transform", source)
        self.assertIn("dispatcher.broadcast_message", source)

    def test_game_waits_for_server_acceptance_before_advancing(self):
        source = GAME.read_text()

        self.assertIn("multiplayer_controller", source)
        self.assertIn("request_local_drop", source)
        self.assertIn("apply_authoritative_drop", source)
        self.assertIn("set_multiplayer_turn_enabled", source)

    def test_controller_maps_server_state_and_drop_to_game(self):
        source = CONTROLLER.read_text()

        self.assertIn("OP_STATE", source)
        self.assertIn("OP_DROP", source)
        self.assertIn("apply_authoritative_drop", source)
        self.assertIn("turn_user_id", source)
        self.assertIn("send_match_data", source)


if __name__ == "__main__":
    unittest.main()
