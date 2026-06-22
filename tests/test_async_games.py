import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "backend" / "modules" / "rooms.lua"
SOCKET = ROOT / "backend" / "client" / "nakama_socket.gd"
LOBBY_SCRIPT = ROOT / "frontend" / "multiplayer" / "lobby.gd"
LOBBY_SCENE = ROOT / "frontend" / "multiplayer" / "lobby.tscn"


class AsyncGamesContractTest(unittest.TestCase):
    def test_server_persists_authoritative_async_state(self):
        source = RUNTIME.read_text()

        self.assertIn('ASYNC_COLLECTION = "stackem_async_matches"', source)
        self.assertIn("nk.storage_write", source)
        self.assertIn("persist_async_state", source)
        self.assertIn("canonical_snapshot", source)
        self.assertIn("participant_ids", source)

    def test_server_lists_only_participant_games_and_resumes_them(self):
        source = RUNTIME.read_text()

        self.assertIn("list_async_games", source)
        self.assertIn("resume_async_game", source)
        self.assertIn("nk.storage_list", source)
        self.assertIn("nk.storage_read", source)
        self.assertIn("resume_state", source)
        self.assertIn("is_participant", source)
        self.assertIn("local room = shallow_copy(snapshot.room)", source)
        self.assertNotIn("local room = snapshot.room or {}", source)
        self.assertIn('nk.register_rpc(list_async_games, "list_async_games")', source)
        self.assertIn('nk.register_rpc(resume_async_game, "resume_async_game")', source)

    def test_async_disconnect_preserves_membership(self):
        source = RUNTIME.read_text()

        self.assertIn("player.online = false", source)
        self.assertIn("player.session_id = \"\"", source)
        self.assertIn("if state.room.asynchronous then", source)

    def test_socket_and_lobby_expose_resumable_games(self):
        socket_source = SOCKET.read_text()
        lobby_script = LOBBY_SCRIPT.read_text()
        lobby_scene = LOBBY_SCENE.read_text()

        self.assertIn("signal async_games_listed", socket_source)
        self.assertIn("signal async_game_resumed", socket_source)
        self.assertIn('func list_async_games(', socket_source)
        self.assertIn('func resume_async_game(', socket_source)
        self.assertIn('"list_async_games"', socket_source)
        self.assertIn('"resume_async_game"', socket_source)

        self.assertIn("_render_async_games", lobby_script)
        self.assertIn("_resume_async_game", lobby_script)
        self.assertIn('name="AsyncGames"', lobby_scene)
        self.assertIn('name="RefreshAsyncButton"', lobby_scene)


if __name__ == "__main__":
    unittest.main()
