import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
CONTROLLER = ROOT / "frontend" / "multiplayer" / "same_pieces_controller.gd"
HUD = ROOT / "frontend" / "multiplayer" / "match_hud.gd"


class PieceBringerModeContractTest(unittest.TestCase):
    def test_server_collects_ordered_player_loadouts(self):
        source = RUNTIME.read_text()

        self.assertIn("OP_LOADOUT", source)
        self.assertIn("player_loadouts", source)
        self.assertIn("loadout_size", source)
        self.assertIn("handle_loadout_submission", source)

    def test_server_interleaves_loadouts_into_authoritative_queue(self):
        source = RUNTIME.read_text()

        self.assertIn("build_interleaved_piece_queue", source)
        self.assertIn("piece_queue", source)
        self.assertIn("expected_asset_index", source)
        self.assertIn("payload.asset_index == expected_asset_index", source)

    def test_loadout_and_queue_are_persisted(self):
        source = RUNTIME.read_text()

        persistent = source[source.index("local function persistent_snapshot") :]
        self.assertIn("player_loadouts", persistent)
        self.assertIn("piece_queue", persistent)

    def test_client_supports_ordered_loadout_selection(self):
        controller = CONTROLLER.read_text()
        hud = HUD.read_text()

        self.assertIn("OP_LOADOUT", controller)
        self.assertIn("loadout_selection", controller)
        self.assertIn("show_loadout_choices", hud)
        self.assertIn("Loadout", hud)


if __name__ == "__main__":
    unittest.main()
