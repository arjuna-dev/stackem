import json
import unittest
from pathlib import Path


class Foundation(unittest.TestCase):
    def test_mode_isolation(self):
        rules = json.loads((Path(__file__).parents[1] / "mode_rules.json").read_text())
        modes = rules["modes"]
        self.assertEqual(len(modes), 8)
        self.assertEqual(sum(m["online"] for m in modes.values()), 5)
        for key, mode in modes.items():
            self.assertEqual(mode["powers"], ["glue", "lock", "undo"] if key.endswith("forge") else [])
            self.assertEqual(mode["optional_retirement"], key.endswith(("rise", "forge")))
        self.assertEqual(modes["sky_race"]["seconds"], 60)
        self.assertEqual(modes["stack_sprint"]["seconds"], 180)

    def test_clock_wiring(self):
        root = Path(__file__).parents[1]
        self.assertIn('nk.file_read("mode_rules.json")', (root / 'backend/modules/arena.lua').read_text())
        self.assertIn('preload("res://mode_rules.json")', (root / 'game_modes.gd').read_text())

    def test_version_handshake(self):
        root = Path(__file__).parents[1]
        self.assertIn('req.protocol ~= contract.protocol', (root / 'backend/modules/arena.lua').read_text())
        self.assertIn('event.get("protocol"', (root / 'frontend/multiplayer/nakama_arena.gd').read_text())

    def test_avatar_profile(self):
        social = (Path(__file__).parents[1] / "backend/modules/social.lua").read_text()
        self.assertIn('req.action == "avatar"', social)
        self.assertIn('avatar=M.avatar(uid)', social)
        self.assertIn('cosmetics.equip(uid,"avatar",req.avatar)', social)
        arena = Path("backend/modules/arena.lua").read_text()
        self.assertIn("social.avatar(p.user_id)", arena)
        self.assertIn("social.avatar(p.id)", arena)

    def test_competitive_scopes(self):
        root = Path(__file__).parents[1]
        panel = (root / "frontend/leaderboard/leaderboard_panel.gd").read_text()
        arena = (root / "backend/modules/arena.lua").read_text()
        boards = (root / "backend/modules/leaderboards.lua").read_text()
        self.assertIn("contract.rules_version", boards)
        self.assertIn("contract.rules_version", arena.split("local function finish(")[1].split("update(s,d)")[0])
        self.assertIn("Modes.board_scope", panel)

    def test_resume_uses_restored_board(self):
        root = Path(__file__).parents[1]
        menu = (root / "frontend/menu/infinite_menu.gd").read_text()
        resume = menu.split("func _resume()")[1].split("func confirm_leave()")[0]
        self.assertIn("app._infinite_scope(game)", resume.split("Save.consume(game)")[1])

    def test_shared_retirement_wiring(self):
        root = Path(__file__).resolve().parents[1]
        server = (root / "backend/modules/arena.lua").read_text()
        client = (root / "frontend/multiplayer/arena.gd").read_text()
        self.assertIn("local expected = s.auto_lock and math.min(count,40) or count", server)
        self.assertIn("msg.auto_lock = s.auto_lock", server)
        self.assertIn('"auto_lock":app.infinite_menu.Prefs.values.get("auto_lock",false)', client)
