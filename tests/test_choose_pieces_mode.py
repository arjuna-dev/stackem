import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
CONTROLLER = ROOT / "frontend" / "multiplayer" / "same_pieces_controller.gd"
HUD = ROOT / "frontend" / "multiplayer" / "match_hud.gd"
GAME = ROOT / "main.gd"


class ChoosePiecesModeContractTest(unittest.TestCase):
    def test_server_owns_draft_pool_turns_and_inventories(self):
        source = RUNTIME.read_text()

        self.assertIn("OP_DRAFT", source)
        self.assertIn("draft_pool", source)
        self.assertIn("draft_turn_user_id", source)
        self.assertIn("piece_inventories", source)
        self.assertIn("start_choose_pieces_draft", source)
        self.assertIn("handle_draft_choice", source)

    def test_drop_requires_an_owned_asset(self):
        source = RUNTIME.read_text()

        self.assertIn("consume_owned_asset", source)
        self.assertIn("payload.asset_index", source)
        self.assertIn("state.room.mode ~= \"choose_pieces\"", source)

    def test_client_separates_sequence_from_asset_identity(self):
        game = GAME.read_text()
        controller = CONTROLLER.read_text()

        self.assertIn("set_multiplayer_asset", game)
        self.assertIn("multiplayer_piece_index", game)
        self.assertIn('"asset_index"', controller)

    def test_hud_exposes_draft_and_inventory_selection(self):
        hud = HUD.read_text()
        controller = CONTROLLER.read_text()

        self.assertIn("piece_chosen", hud)
        self.assertIn("show_piece_choices", hud)
        self.assertIn("draft_pool", controller)
        self.assertIn("piece_inventories", controller)


if __name__ == "__main__":
    unittest.main()
