import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
APP = ROOT / "app.gd"
CONTROLLER = ROOT / "frontend" / "multiplayer" / "live_race_controller.gd"
HUD = ROOT / "frontend" / "multiplayer" / "match_hud.gd"


class LiveRaceModesContractTest(unittest.TestCase):
    def test_server_tracks_independent_player_races(self):
        source = RUNTIME.read_text()

        self.assertIn("OP_LIVE_DROP", source)
        self.assertIn("OP_LIVE_SNAPSHOT", source)
        self.assertIn("live_progress", source)
        self.assertIn("handle_live_drop", source)
        self.assertIn("handle_live_snapshot", source)

    def test_live_modes_have_distinct_finish_conditions(self):
        source = RUNTIME.read_text()

        self.assertIn('state.room.mode == "live_height"', source)
        self.assertIn("state.room.target_height_cm", source)
        self.assertIn('state.room.mode == "live_all_pieces"', source)
        self.assertIn("state.room.max_pieces", source)
        self.assertIn("race_finished_at_ms", source)

    def test_live_actions_are_scoped_to_sender_progress(self):
        source = RUNTIME.read_text()

        self.assertIn("state.live_progress[player_user_id]", source)
        self.assertIn("progress.piece_index", source)
        self.assertIn("progress.canonical_snapshot", source)
        self.assertIn("winner_user_id", source)

    def test_app_selects_live_controller_and_hud_shows_race_progress(self):
        app = APP.read_text()
        controller = (ROOT / "frontend/multiplayer/arena.gd").read_text()
        self.assertIn("frontend/multiplayer/arena.gd", app)
        self.assertIn('mode in ["pieces","height"]', controller)
        self.assertIn("game.stack_settled.connect", controller)
        self.assertIn("data.seconds", controller)
        self.assertIn("p.lives", controller)
        self.assertIn("p.height", controller)


if __name__ == "__main__":
    unittest.main()
