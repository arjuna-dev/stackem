import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
GAME = ROOT / "main.gd"
CONTROLLER = ROOT / "frontend" / "multiplayer" / "same_pieces_controller.gd"


class TowerReconciliationContractTest(unittest.TestCase):
    def test_server_gates_canonical_snapshots(self):
        source = RUNTIME.read_text()

        self.assertIn("OP_TOWER_SNAPSHOT", source)
        self.assertIn('state.phase = "settling"', source)
        self.assertIn("snapshot_owner_user_id", source)
        self.assertIn("message.sender.user_id == state.snapshot_owner_user_id", source)
        self.assertIn("payload.after_piece_index == state.piece_index", source)
        self.assertIn("validate_snapshot", source)
        self.assertIn("settlement_deadline_ms", source)

    def test_turn_advances_only_after_snapshot_or_settlement_timeout(self):
        source = RUNTIME.read_text()

        drop_branch = source[source.index("elseif message.op_code == OP_DROP") :]
        snapshot_branch = source[source.index("elseif message.op_code == OP_TOWER_SNAPSHOT") :]

        self.assertIn('state.phase = "settling"', drop_branch)
        self.assertIn("advance_turn(state)", snapshot_branch)
        self.assertIn("snapshot_timeout", source)

    def test_game_can_capture_and_apply_piece_indexed_snapshots(self):
        source = GAME.read_text()

        self.assertIn("capture_tower_snapshot", source)
        self.assertIn("is_tower_settled", source)
        self.assertIn("apply_tower_snapshot", source)
        self.assertIn("multiplayer_piece_index", source)
        self.assertIn("apply_manual_transform", source)

    def test_controller_publishes_and_consumes_snapshots(self):
        source = CONTROLLER.read_text()

        self.assertIn("OP_TOWER_SNAPSHOT", source)
        self.assertIn("capture_tower_snapshot", source)
        self.assertIn("apply_tower_snapshot", source)
        self.assertIn("snapshot_owner_user_id", source)


if __name__ == "__main__":
    unittest.main()
