import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class RequestedModeChanges(unittest.TestCase):
    def test_sprint_tracks_controlled_piece(self):
        source = (ROOT / 'frontend/multiplayer/race_board.gd').read_text()
        control = source.split('func _control(piece, lift: bool) -> void:', 1)[1].split('\nfunc ', 1)[0]
        self.assertIn('game.camera.set_focus_target(piece)', control)

    def test_social_labels_say_friends(self):
        for name in ('frontend/menu/game_menu.gd', 'frontend/social/contacts_screen.gd'):
            source = (ROOT / name).read_text()
            self.assertNotIn('"Contacts"', source)
            self.assertNotIn('No contacts yet.', source)
