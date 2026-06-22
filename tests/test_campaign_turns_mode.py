import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
GAME = ROOT / "main.gd"
OBJECT = ROOT / "obj_x.gd"
CONTROLLER = ROOT / "frontend" / "multiplayer" / "same_pieces_controller.gd"
HUD = ROOT / "frontend" / "multiplayer" / "match_hud.gd"
LOBBY = ROOT / "frontend" / "multiplayer" / "lobby.tscn"


class CampaignTurnsModeContractTest(unittest.TestCase):
    def test_room_configuration_contains_level_goal_and_piece_budget(self):
        runtime = RUNTIME.read_text()
        lobby = LOBBY.read_text()

        self.assertIn("level_id", runtime)
        self.assertIn("target_height_cm", runtime)
        self.assertIn("max_pieces", runtime)
        self.assertIn('name="LevelId"', lobby)
        self.assertIn('name="TargetHeight"', lobby)
        self.assertIn('name="MaxPieces"', lobby)

    def test_canonical_snapshot_drives_campaign_progress(self):
        runtime = RUNTIME.read_text()

        self.assertIn("tower_height_cm", runtime)
        self.assertIn("campaign_progress", runtime)
        self.assertIn("evaluate_campaign_completion", runtime)
        self.assertIn("calculate_campaign_match_score", runtime)
        self.assertIn('state.campaign_result = "completed"', runtime)
        self.assertIn('state.campaign_result = "piece_budget_exhausted"', runtime)

    def test_completed_campaign_is_written_to_global_leaderboard_by_server(self):
        runtime = RUNTIME.read_text()

        self.assertIn('CAMPAIGN_LEADERBOARD_ID = "campaign_global_v1"', runtime)
        self.assertIn("record_campaign_result", runtime)
        self.assertIn("nk.leaderboard_record_write", runtime)
        self.assertIn("campaign_score_recorded", runtime)

    def test_game_measures_height_from_physics_geometry(self):
        game = GAME.read_text()
        obj = OBJECT.read_text()

        self.assertIn("get_tower_height_cm", game)
        self.assertIn('"tower_height_cm": get_tower_height_cm()', game)
        self.assertIn("get_world_top_y", obj)
        self.assertIn("CollisionShape3D", obj)
        self.assertIn("get_debug_mesh", obj)

    def test_controller_and_hud_present_campaign_progress(self):
        controller = CONTROLLER.read_text()
        hud = HUD.read_text()

        self.assertIn("campaign_turns", controller)
        self.assertIn("tower_height_cm", controller)
        self.assertIn("Target:", hud)
        self.assertIn("Score:", hud)
        self.assertIn("campaign_result", hud)


if __name__ == "__main__":
    unittest.main()
