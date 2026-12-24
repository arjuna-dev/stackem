import os
import subprocess
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
COMPOSE_FILE = ROOT / "docker-compose.yml"
ENV_EXAMPLE = ROOT / ".env.example"
NAKAMA_CONFIG = ROOT / "backend" / "nakama.yml"


class BackendStackContractTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        env = os.environ.copy()
        env["POSTGRES_PASSWORD"] = "test-postgres-password"
        env["NAKAMA_SERVER_KEY"] = "test-server-key"
        env["NAKAMA_SESSION_KEY"] = "test-session-key"
        env["NAKAMA_REFRESH_ENCRYPTION_KEY"] = "test-refresh-encryption-key"
        env["NAKAMA_CONSOLE_PASSWORD"] = "test-console-password"

        result = subprocess.run(
            ["docker", "compose", "-f", str(COMPOSE_FILE), "config"],
            cwd=ROOT,
            env=env,
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise AssertionError(
                "docker compose config must succeed:\n"
                f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
            )
        cls.rendered_compose = result.stdout

    def test_required_files_exist(self):
        self.assertTrue(COMPOSE_FILE.is_file())
        self.assertTrue(ENV_EXAMPLE.is_file())
        self.assertTrue(NAKAMA_CONFIG.is_file())

    def test_stack_contains_postgres_and_nakama(self):
        self.assertIn("postgres:", self.rendered_compose)
        self.assertIn("nakama:", self.rendered_compose)
        self.assertIn("heroiclabs/nakama:", self.rendered_compose)

    def test_database_is_persistent_and_health_checked(self):
        self.assertIn("pg_isready", self.rendered_compose)
        self.assertIn("postgres_data:", self.rendered_compose)
        self.assertIn("/var/lib/postgresql/data", self.rendered_compose)

    def test_nakama_waits_for_healthy_database_and_runs_migrations(self):
        self.assertIn("condition: service_healthy", self.rendered_compose)
        self.assertIn("migrate up", self.rendered_compose)
        self.assertIn("/nakama/data/nakama.yml", self.rendered_compose)

    def test_nakama_exposes_api_realtime_and_console_ports(self):
        self.assertIn("7349", self.rendered_compose)
        self.assertIn("7350", self.rendered_compose)
        self.assertIn("7351", self.rendered_compose)

    def test_secrets_are_documented_but_not_hardcoded_in_config(self):
        env_template = ENV_EXAMPLE.read_text()
        nakama_config = NAKAMA_CONFIG.read_text()

        self.assertIn("POSTGRES_PASSWORD=", env_template)
        self.assertIn("NAKAMA_SERVER_KEY=", env_template)
        self.assertIn("NAKAMA_REFRESH_ENCRYPTION_KEY=", env_template)
        self.assertIn("NAKAMA_CONSOLE_PASSWORD=", env_template)
        self.assertIn(
            '--session.refresh_encryption_key "test-refresh-encryption-key"',
            self.rendered_compose,
        )
        self.assertNotIn(
            '--session.refresh_encryption_key "test-server-key"',
            self.rendered_compose,
        )
        self.assertNotIn("defaultkey", nakama_config)
        self.assertNotIn("password", nakama_config.lower())

    def test_production_only_exposes_the_api_on_loopback(self):
        env = os.environ.copy()
        for name in ("POSTGRES_PASSWORD", "NAKAMA_SERVER_KEY", "NAKAMA_SESSION_KEY",
                     "NAKAMA_REFRESH_ENCRYPTION_KEY", "NAKAMA_CONSOLE_PASSWORD",
                     "NAKAMA_RUNTIME_HTTP_KEY", "NAKAMA_CONSOLE_SIGNING_KEY"):
            env[name] = "test-value"
        result = subprocess.run(
            ["docker", "compose", "-f", str(COMPOSE_FILE), "-f",
             str(ROOT / "docker-compose.production.yml"), "config", "--format", "json"],
            cwd=ROOT, env=env, text=True, capture_output=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        import json
        ports = json.loads(result.stdout)["services"]["nakama"]["ports"]
        self.assertEqual(len(ports), 1)
        self.assertEqual(ports[0]["host_ip"], "127.0.0.1")
        self.assertEqual(ports[0]["target"], 7350)

    def test_production_google_auth_restricts_accepted_clients(self):
        config = (ROOT / "backend" / "nakama.production.yml").read_text()
        self.assertIn("google_auth:", config)
        self.assertIn("client_ids:", config)
        self.assertLessEqual(len(config.splitlines()[0].split(":", 1)[1].strip()), 16)
        self.assertIn("211663738823-t7i9ov0ccickhi5qje41tio36btqq13l.apps.googleusercontent.com", config)
        self.assertIn("heroiclabs/nakama:3.43.1", (ROOT / "docker-compose.production.yml").read_text())
        production = (ROOT / "docker-compose.production.yml").read_text()
        self.assertIn('--runtime.http_key "${NAKAMA_RUNTIME_HTTP_KEY:?required}"', production)
        self.assertIn('--console.signing_key "${NAKAMA_CONSOLE_SIGNING_KEY:?required}"', production)


if __name__ == "__main__":
    unittest.main()
