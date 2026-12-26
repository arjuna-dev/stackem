"""Exercise cosmetics on a disposable loopback-only Nakama and PostgreSQL."""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile
import time
from uuid import UUID

from provision_cosmetics import build_config, digest, write_private

ROOT = Path(__file__).resolve().parents[1]
ROLES = ("santiago", "alejandro")
REWARDS = ("cosmic_obsidian", "crimson_dodecahedron", "cyber_black_icosahedron", "obsidian_spectrum")


def configure(fixture):
    """Use unpredictable synthetic codes. Exercise private rules beyond the four defaults."""
    accounts = {role: str(UUID(fixture[role]["id"])) for role in ROLES}
    theme, crimson, cyber, blocks = REWARDS
    names = {"theme": theme, "santiago": crimson, "alejandro": cyber, "blocks": blocks}
    fixture["codes"] = {name: secrets.token_hex(20) + "aBc" for name in names}
    config = build_config(accounts, {item: fixture["codes"][name] for name, item in names.items()})

    def campaign(name, items, limit, **options):
        code = secrets.token_hex(20) + "aBc"
        fixture["codes"][name] = code
        config["rules"][digest(code)] = {
            "id": name, "items": items, "global_limit": limit, "account_limit": 1,
            "enabled": True, **options,
        }

    campaign("race", [theme], 1)
    campaign("disabled", [blocks], 2, enabled=False)
    campaign("expired", [blocks], 2, expires_at=int(time.time()) - 1)
    campaign("bundle", [cyber, blocks], 1, expires_at=int(time.time()) + 3600)
    campaign("ineligible", [crimson, cyber], 1)
    return config


def run(image):
    name = "stackemcosmetics" + secrets.token_hex(6)
    env = os.environ.copy()
    for line in (ROOT / ".env.example").read_text().splitlines():
        key, _, value = line.partition("=")
        if value:
            env[key] = secrets.token_hex(32)

    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        override = tmp / "test.yml"
        fixture_path = tmp / "accounts.json"
        private = tmp / "cosmetics.private.json"

        env["STACKEM_COSMETICS_FILE"] = str(private)
        extra_files = []

        def compose(*args, **options):
            return subprocess.run(["docker", "compose", "-p", name, "--env-file", ".env.example",
                                   "-f", "docker-compose.yml", "-f", str(override), *extra_files, *args],
                                  cwd=ROOT, env=env, text=True, check=True, **options)

        def start(configured=False):
            extra_files[:] = ["-f", "compose.cosmetics.yml"] if configured else []
            override.write_text('services:\n  postgres:\n    healthcheck:\n      interval: 1s\n'
                                f'  nakama:\n    image: heroiclabs/nakama:{image}\n'
                                '    stop_grace_period: 2s\n    healthcheck:\n      interval: 1s\n      retries: 20\n'
                                '    ports: !override\n      - "127.0.0.1::7350"\n')
            compose("up", "-d", "--wait", "--wait-timeout", "40")
            port = compose("port", "nakama", "7350", capture_output=True).stdout.strip()
            assert port.startswith("127.0.0.1:")
            env["STACKEM_URL"] = "http://" + port

        def query(sql):
            return compose("exec", "-T", "postgres", "psql", "-U", "postgres", "-d", "nakama",
                           "-v", "ON_ERROR_STOP=1", "-qtA", input=sql, capture_output=True).stdout.strip()

        def exercise(mode):
            subprocess.run(["node", "scripts/test_cosmetics.mjs", mode, str(fixture_path)],
                           cwd=ROOT, env=env, check=True, timeout=40)

        try:
            print("Checking isolated Nakama", image, flush=True)
            start()
            exercise("--provision")
            fixture = json.loads(fixture_path.read_text())
            config = configure(fixture)
            fixture_path.write_text(json.dumps(fixture))
            write_private(private, config)

            # Seed authentic pre-inventory rows in this disposable database only.
            for role, avatar in (("santiago", "mint"), ("alejandro", "pink"), ("other", "cyber_black_icosahedron")):
                uid = str(UUID(fixture[role]["id"]))
                value = json.dumps({"avatar": avatar})
                query(f"""INSERT INTO storage (collection,key,user_id,value,version,read,write)
                          VALUES ('stackem_profiles','avatar','{uid}','{value}',md5('{value}'),0,0);""")
            uid = str(UUID(fixture["other"]["id"]))
            fake = json.dumps({"grants": {item: True for item in REWARDS}})
            query(f"""INSERT INTO storage (collection,key,user_id,value,version,read,write)
                      VALUES ('stackem_cosmetics','inventory:{uid}','{uid}','{fake}',md5('{fake}'),0,0);""")
            start(True)
            exercise("--configured")
            ledger = json.loads(query("""SELECT value FROM storage WHERE collection='stackem_cosmetics'
                                         AND key='redemptions' AND read=0 AND write=0
                                         AND user_id='00000000-0000-0000-0000-000000000000';"""))
            s, a = (fixture[role]["id"] for role in ROLES)
            assert {item: set(ids) for item, ids in ledger["owners"].items()} == {
                "cosmic_obsidian": {s, a}, "crimson_dodecahedron": {s},
                "cyber_black_icosahedron": {a}, "obsidian_spectrum": {s, a}}
            assert len(ledger["campaigns"]) == 5
            for counts in ledger["campaigns"].values():
                assert counts["total"] == 1 and list(counts["accounts"].values()) == [1]
            print("PASS private server ledger, exact owner sets and atomic claim totals", flush=True)
            logs = compose("logs", "--no-color", "nakama", capture_output=True).stdout.lower()
            assert all(code.lower() not in logs for code in fixture["codes"].values()), "Code leaked into logs"
            assert fixture["credentials"]["password"] not in logs, "Credential leaked into logs"
            assert not re.search(r"eyj[\w-]+\.eyj[\w-]+\.[\w-]+", logs), "Token leaked into logs"
            for line in logs.splitlines():
                if "cosmetic entitlement granted" in line or "redemption attempt limit" in line:
                    assert not any(account in line for account in (s, a, fixture["other"]["id"])), "Raw ID in audit log"
            assert "cosmetic entitlement granted" in logs and "redemption attempt limit" in logs
            print("PASS redacted entitlement and rate limit logs", flush=True)
            start()
            exercise("--persist")
        finally:
            compose("down", "-v")
    print("PASS isolated cosmetics integration", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", choices=["3.39.0", "3.43.1"], default="3.39.0")
    run(parser.parse_args().image)
