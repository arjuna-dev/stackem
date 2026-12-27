"""Private redemption configuration uses synthetic credentials in every test."""
import json
from pathlib import Path
import secrets
import tempfile
import unittest


class ProvisionCosmetics(unittest.TestCase):
    def setUp(self):
        from scripts import provision_cosmetics
        self.provision = provision_cosmetics
        self.codes = {item: secrets.token_hex(24) + "aB" for item in provision_cosmetics.ITEM_LIMITS}

    def test_private_defaults_and_exclusive_file(self):
        config = self.provision.build_config(self.codes)
        self.assertNotIn("accounts", config)
        self.assertEqual(len(config["rules"]), 4)
        self.assertFalse(any(code in json.dumps(config) for code in self.codes.values()))
        expected = {"cosmic_obsidian": 2, "crimson_dodecahedron": 1,
                    "cyber_black_icosahedron": 1, "obsidian_spectrum": 2}
        for item, limit in expected.items():
            digest = self.provision.digest(self.codes[item].swapcase())
            self.assertEqual(config["rules"][digest],
                             dict(id=item, items=[item], enabled=True, account_limit=1, global_limit=limit))
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "cosmetics.private.json"
            self.provision.write_private(target, config)
            self.assertEqual(target.stat().st_mode & 0o777, 0o600)
            self.assertEqual(json.loads(target.read_text()), config)
            with self.assertRaises(FileExistsError):
                self.provision.write_private(target, config)
        with self.assertRaises(ValueError):
            self.provision.write_private(Path(__file__).parent / "cosmetics.private.json", config)

    def test_invalid_and_duplicate_codes_fail_closed(self):
        for bad in ("", " ", "a\nb", "x" * 129, self.codes["cosmic_obsidian"].swapcase()):
            with self.assertRaises(ValueError):
                self.provision.build_config(dict(self.codes, obsidian_spectrum=bad))
