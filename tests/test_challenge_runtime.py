import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class ChallengeRuntimeContractTest(unittest.TestCase):
    def test_social_rpc_stores_invites_and_checks_contacts(self):
        source = (ROOT / "backend/modules/social.lua").read_text()
        self.assertIn('nk.register_rpc(social_rpc,"stackem_social")', source)
        for action in ("contacts", "add", "remove", "challenge", "inbox", "accept", "dismiss", "run"):
            self.assertIn(f'req.action == "{action}"', source)
        self.assertIn("is_contact(uid,req.id)", source)
        self.assertIn("nk.notification_send", source)
        self.assertIn("nk.notifications_delete_id", source)
        self.assertIn("stackem_challenges", source)

    def test_stack_mounts_the_social_module(self):
        self.assertIn("backend/modules/social.lua", (ROOT / "docker-compose.yml").read_text())
        self.assertIn("social.remember", (ROOT / "backend/modules/arena.lua").read_text())

    def test_ui_sends_and_accepts_invites_without_copying(self):
        screen = (ROOT / "frontend/social/contacts_screen.gd").read_text()
        game = (ROOT / "main.gd").read_text()
        app = (ROOT / "app.gd").read_text()
        self.assertIn("Challenge friend with same pieces", game)
        self.assertIn("challenge_friend_requested.connect(contacts.open_contacts)", app)
        for action in ("challenge", "inbox", "accept", "dismiss"):
            self.assertIn(f'"{action}"', screen)
        self.assertIn("challenge_received.emit(data)", screen)
        self.assertNotIn("Copy code", game)


if __name__ == "__main__":
    unittest.main()
