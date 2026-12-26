"""Check social features against disposable local Nakama and PostgreSQL containers.

Requires Docker and Node.js with built-in WebSocket support. Run from any directory:
    python3 scripts/check_social_nakama.py
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def docker(*args):
    return subprocess.check_output(
        ["docker", *args], stderr=subprocess.STDOUT, text=True
    ).strip()


def request(base, path, body, token=None):
    authorization = "Bearer " + token if token else "Basic " + base64.b64encode(b"defaultkey:").decode()
    headers = {"Content-Type": "application/json", "Authorization": authorization}
    req = urllib.request.Request(base + path, json.dumps(body).encode(), headers, method="POST")
    with urllib.request.urlopen(req, timeout=8) as response:
        return json.load(response)


def main():
    suffix = uuid.uuid4().hex[:8]
    network = "stackem-check-" + suffix
    pg, nk = network + "-pg", network + "-nk"
    try:
        docker("network", "create", network)
        docker("run", "--rm", "-d", "--name", pg, "--network", network,
               "-e", "POSTGRES_PASSWORD=localcheck", "-e", "POSTGRES_DB=nakama",
               "--tmpfs", "/var/lib/postgresql/data", "postgres:16.8-alpine")
        for _ in range(60):
            try:
                docker("exec", pg, "pg_isready", "-U", "postgres", "-d", "nakama")
                break
            except subprocess.CalledProcessError:
                time.sleep(1)
        else:
            raise RuntimeError("PostgreSQL did not start")

        mounts = [
            ("backend/nakama.yml", "/nakama/data/nakama.yml"),
            ("architecture_groups.json", "/nakama/data/modules/architecture_groups.json"),
            ("mode_rules.json", "/nakama/data/modules/mode_rules.json"),
            ("infinite_pieces.json", "/nakama/data/modules/infinite_pieces.json"),
            ("native_piece_catalog.gd", "/nakama/data/modules/catalog.txt"),
        ]
        mounts.extend(
            (str(path.relative_to(ROOT)), "/nakama/data/modules/" + path.name)
            for path in (ROOT / "backend/modules").glob("*.lua")
            if path.name != "google_exchange.lua"
        )
        args = ["run", "--rm", "-d", "--name", nk, "--network", network,
                "-p", "127.0.0.1::7350", "--entrypoint", "/bin/sh"]
        for src, dst in mounts:
            args.extend(["-v", str(ROOT / src) + ":" + dst + ":ro"])
        address = "postgres:localcheck@" + pg + ":5432/nakama"
        args.extend(["heroiclabs/nakama:3.43.1", "-ec",
                     "/nakama/nakama migrate up --database.address " + address +
                     "; exec /nakama/nakama --config /nakama/data/nakama.yml --database.address " + address])
        docker(*args)
        port = docker("port", nk, "7350/tcp").rsplit(":", 1)[1]
        base = "http://127.0.0.1:" + port
        for _ in range(60):
            try:
                with urllib.request.urlopen(base + "/healthcheck", timeout=2) as response:
                    response.read()
                break
            except OSError:
                time.sleep(1)
        else:
            raise RuntimeError("Nakama did not start: " + docker("logs", nk)[-2500:])

        def rpc(name, body, token):
            return request(base, "/v2/rpc/" + name + "?unwrap=true", body, token)

        a = request(base, "/v2/account/authenticate/device?create=true", {"id": "check-a-" + suffix})["token"]
        b = request(base, "/v2/account/authenticate/device?create=true", {"id": "check-b-" + suffix})["token"]
        alice, bob = "Alice_" + suffix, "Bob_" + suffix
        assert rpc("stackem_social", {"action": "rename", "name": alice}, a)["ok"]
        assert rpc("stackem_social", {"action": "rename", "name": bob}, b)["ok"]
        assert rpc("stackem_social", {"action": "add", "username": bob}, a)["ok"]
        contact = rpc("stackem_social", {"action": "contacts"}, a)["contacts"][0]
        code = "STACKEM1:YWJj"
        assert rpc("stackem_social", {"action": "challenge", "id": contact["id"], "code": code}, a)["ok"]
        invites = rpc("stackem_social", {"action": "inbox"}, b)["invites"]
        assert len(invites) == 1
        assert rpc("stackem_social", {"action": "accept", "id": invites[0]["id"]}, b)["code"] == code
        assert not rpc("stackem_social", {"action": "inbox"}, b).get("invites")
        assert rpc("write_score", {"scope": "infinite_rules2_v1", "score": 1234, "pieces": 4,
                                   "elapsed_ms": 12000, "powers": {"swap": 1}, "code": code}, a)["ok"]
        record = rpc("list_scores", {"scope": "infinite_rules2_v1", "view": "world"}, b)["records"][0]
        assert int(record["score"]) == 1234 and record["metadata"]["pieces"] == 4
        assert record["username"] == alice
        assert not rpc("stackem_social", {"action": "run", "scope": "infinite_rules2_v1",
                                         "id": contact["id"]}, a)["ok"]

        party = rpc("stackem_arena", {"action": "create", "protocol": 2, "rules_version": 1,
                                     "mode": "coop", "capacity": 2}, a)
        subprocess.run(
            ["node", str(ROOT / "scripts/check_party_invites_nakama.mjs")], check=True,
            env={**os.environ, "BASE": base, "A": a, "B": b, "ROOM": party["match_id"],
                 "FRIEND": contact["id"]}, timeout=30,
        )
        if "--party-only" in sys.argv:
            return

        with ThreadPoolExecutor(max_workers=8) as pool:
            rooms = list(pool.map(
                lambda i: rpc("stackem_arena", {"action": "public", "protocol":2, "rules_version":1, "mode": "survival"},
                              a if i % 2 else b)["match_id"], range(8)))
        assert len(set(rooms)) == 1, "Concurrent searches created separate rooms"
        room = rpc("stackem_arena", {"action": "public", "protocol":2, "rules_version":1, "mode": "coop"}, a)
        assert room["event"] == "room"
        subprocess.run(
            ["node", str(ROOT / "scripts/check_social_nakama_ws.mjs")], check=True,
            env={**os.environ, "BASE": base, "A": a, "B": b, "ROOM": room["match_id"]}, timeout=30,
        )
        contacts = rpc("stackem_social", {"action": "contacts"}, b)["contacts"]
        assert any(contact["name"] == alice for contact in contacts), "Automatic contact missing"
        print("Passed: profiles, contacts, invites, scores and concurrent public matchmaking")
    except Exception:
        try:
            print("Nakama log tail:", docker("logs", nk)[-3000:])
        except subprocess.CalledProcessError:
            pass
        raise
    finally:
        for container in (nk, pg):
            try:
                docker("rm", "-f", container)
            except subprocess.CalledProcessError:
                pass
        try:
            docker("network", "rm", network)
        except subprocess.CalledProcessError:
            pass


if __name__ == "__main__":
    main()
