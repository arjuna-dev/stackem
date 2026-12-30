import tempfile
import unittest
from pathlib import Path

from scripts import export_web


class WebSignInTest(unittest.TestCase):
    def test_hosted_web_client_is_accepted_by_nakama(self):
        root = Path(__file__).resolve().parents[1]
        config = (root / "scripts/online_config.gd").read_text()
        server = (root / "backend/nakama.production.yml").read_text()
        web_client = next(line.split('"')[1] for line in config.splitlines()
                          if line.startswith("const GOOGLE_WEB_CLIENT_ID"))
        self.assertTrue(web_client.endswith(".apps.googleusercontent.com"))
        self.assertIn(f'"{web_client}"', server)

    def test_web_export_contains_the_auth_client(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp).resolve()
            export_web.stage(project, "test")
            self.assertTrue((project / "backend/client/nakama_auth.gd").is_file())
            self.assertTrue((project / "frontend/auth/google_web.gd").is_file())
            self.assertTrue((project / "shaders/glue_slime.gdshader").is_file())

            self.assertTrue((project / "scripts/cosmetics.gd").is_file(), "Web startup must include account inventory")
            self.assertFalse((project / "backend/modules/cosmetics.lua").exists())
            self.assertTrue((project / "backend/client/nakama_leaderboards.gd").is_file(), "Browser menus initialize the leaderboard panel")
