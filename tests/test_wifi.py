import json
import subprocess
import unittest

from scripts.wifi import private_address, ROOT


class WifiTest(unittest.TestCase):
    def test_address(self):
        for bad in ("0.0.0.0", "127.0.0.1", "8.8.8.8", "::1", "169.254.1.1"):
            with self.assertRaises(ValueError):
                private_address(bad)
        self.assertEqual(private_address("192.168.1.20"), "192.168.1.20")

    def test_only_game_port_shared(self):
        ip = "192.168.1.20"
        import os
        cfg = subprocess.check_output([
            "docker", "compose", "--env-file", ".env.example", "-f", "docker-compose.yml",
            "-f", "compose.wifi.yml", "config", "--format", "json"
        ], cwd=ROOT, env=dict(os.environ, STACKEM_WIFI_IP=ip))
        services = json.loads(cfg)["services"]
        self.assertFalse(services["postgres"].get("ports"))
        ports = services["nakama"]["ports"]
        self.assertEqual([(p["host_ip"], p["target"]) for p in ports
                          if p["host_ip"] != "127.0.0.1"], [(ip, 7350)])

    def test_mac_explains_local_network_access(self):
        preset = (ROOT / "export_presets.cfg").read_text().split('name="macOS"')[1].split('name="Web"')[0]
        self.assertIn("NSLocalNetworkUsageDescription", preset)
