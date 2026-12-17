# /// script
# requires-python = ">=3.11"
# dependencies = ["websockets==15.0.1"]
# ///
"""Room server for Stack'em. Physics is simulated by the player making the drop."""
import asyncio
import hashlib
import json
import math
import os
from pathlib import Path
import random
import secrets
import sqlite3
import time

from websockets.asyncio.server import serve, broadcast
from websockets.exceptions import ConnectionClosed

CATALOG = [json.loads(line.strip().rstrip(","))["name"] for line in
           (Path(__file__).resolve().parents[1] / "native_piece_catalog.gd").read_text().splitlines()
           if line.strip().startswith('{"name"')]
INFINITE_TIERS = json.loads((Path(__file__).resolve().parents[1] / "infinite_pieces.json").read_text())


COOP_WINDOW = 40
INFINITE_CAP_CM = 999_900
ELITE_CM = 133_700
MAX_SCORE_CM = 5_999_400  # Accept pending results from earlier versions.


def infinite_piece(height, support=1.0, tower=()):
    choices = [name for tier in INFINITE_TIERS
               if height >= tier["height_cm"] and support >= tier["support"]
               for name in tier["pieces"]]
    for body in reversed(tower[-3:]):
        if len(choices) <= 2:
            break
        name = body["piece"].removeprefix("native:")
        if name in choices:
            choices.remove(name)
    return secrets.choice(choices)


RACES = ("pieces", "height")
MODES = (*RACES, "coop", "survival")
rooms = {}
members = {}
db = None


def send(peers, event, **fields):
    broadcast(peers, json.dumps(dict(event=event, **fields)))


def valid_physics(settings):
    limits = {"mass": 1e7, "bounce": 1, "friction": 1, "linear": 10, "angular": 10}
    return (isinstance(settings, dict) and type(settings.get("rough")) is bool
            and all(type(settings.get(k)) in (int, float) and 0 <= settings[k] <= limit
                    for k, limit in limits.items())
            and settings["mass"] > 0)


def valid_pose(p):
    return (isinstance(p, dict) and isinstance(p.get("origin"), list)
            and ("physics" not in p or valid_physics(p["physics"]))
            and isinstance(p.get("quaternion"), list) and len(p["origin"]) == 3
            and len(p["quaternion"]) == 4
            and all(type(x) in (int, float) and abs(x) < 10000
                    for x in p["origin"] + p["quaternion"])
            and abs(sum(x*x for x in p["quaternion"]) - 1) < .01)


def number(value, maximum=1000000):
    return type(value) in (float, int) and 0 <= value <= maximum and value == int(value)


class Room:
    def __init__(self, mode):
        self.code = secrets.token_hex(3).upper()
        self.mode = mode
        self.players = {}
        self.phase = "lobby"
        self.deadline = 0
        self.turn = ""
        self.order = []
        self.tower = []
        self.settled_count = 0
        self.origin_y = 0
        self.revision = 0
        self.pending = False
        self.best = 0
        self.elite_at = 0
        self.result = ""
        self.task = None

    def join(self, ws, name):
        if len(self.players) >= 4 or self.phase != "lobby":
            return send([ws], "error", message="This room is full or already playing.")
        pid = secrets.token_hex(4)
        self.players[ws] = dict(id=pid, name=name, lives=3, count=0, height=0,
                                current=0, attempt=0)
        members[ws] = self
        send([ws], "joined", id=pid, code=self.code, mode=self.mode)
        self.update()

    def update(self, **extra):
        send(self.players, "state", players=list(self.players.values()), phase=self.phase,
             turn=self.turn, seconds=max(0, math.ceil(self.deadline-time.monotonic())),
             revision=self.revision, best=self.best, result=self.result,
             settled_count=self.settled_count, origin_y=self.origin_y, elite_at=self.elite_at, **extra)

    def alive(self):
        return [p for p in self.players.values() if p["lives"]]

    def advance(self, pid):
        ids = [p["id"] for p in self.players.values()]
        idx = ids.index(pid)
        for candidate in ids[idx+1:] + ids[:idx+1]:
            if any(p["id"] == candidate for p in self.alive()):
                self.turn = candidate
                break

    def finish(self, result):
        self.phase = "finished"
        self.result = result
        self.update()

    def rank(self):
        candidates = self.alive() or list(self.players.values())
        def score(p):
            return (p["count"], p["height"]) if self.mode == "pieces" else (p["height"],)
        top = max(map(score, candidates))
        winners = [p["name"] for p in candidates if score(p) == top]
        self.finish(("Winner: " if len(winners) == 1 else "Tie: ") + ", ".join(winners))

    async def countdown(self):
        while self.phase == "playing":
            if time.monotonic() >= self.deadline:
                self.rank()
                break
            self.update()
            await asyncio.sleep(min(1, max(0, self.deadline-time.monotonic())))

    def start(self, ws):
        if ws != next(iter(self.players)) or self.phase != "lobby":
            return
        if self.mode != "coop" and len(self.players) < 2:
            return send([ws], "error", message="Wait for another player.")
        self.phase = "playing"
        if self.mode in RACES:
            self.order = ["native:" + n for n in
                          ["Cube","Rectangular slab","Octagonal prism","Cylinder","Hexagonal prism",
                           "Decagonal prism","Pentagonal prism","Triangular prism","Beam","Brick"] * 2]
            random.shuffle(self.order)
            self.deadline = time.monotonic() + 120
            self.task = asyncio.create_task(self.countdown())
        else:
            self.turn = self.players[ws]["id"]
            self.order = ["native:" + (infinite_piece(self.best) if self.mode == "coop" else secrets.choice(CATALOG))]
        self.update(start=True, order=self.order)

    def race(self, p, data):
        if time.monotonic() >= self.deadline:
            self.rank()
            return
        if data.get("attempt") != p["attempt"]:
            return
        if data.get("action") == "lost":
            p["lives"] -= 1
            p["attempt"] += 1
            p["current"] = 0
            if not self.alive():
                self.rank()
                return
        elif data.get("action") == "settled":
            count, height = data.get("count"), data.get("height")
            expected = p["current"] + 1
            if not number(count, expected) or count != expected or not number(height, expected * 600):
                return
            p["current"] = int(count)
            p["count"] = max(p["count"], int(count))
            p["height"] = max(p["height"], int(height))
            if count == 20 and self.mode == "pieces":
                self.finish("Winner: " + p["name"] + " stacked all 20 pieces")
                return
        else:
            return
        self.update()

    def shared(self, p, data):
        if self.turn != p["id"] or data.get("revision") != self.revision:
            return
        action = data.get("action")
        if action == "drop" and not self.pending and valid_pose(data.get("pose")):
            self.pending = True
            self.update(drop=data["pose"])
            return
        if not self.pending:
            return
        if action == "lost":
            if self.mode == "coop":
                self.finish("Team best: %.2f m" % (self.best/100))
                return
            p["lives"] -= 1
            self.tower.clear()
            if len(self.alive()) == 1:
                self.finish("Winner: " + self.alive()[0]["name"])
                return
        elif action == "settled":
            poses = data.get("poses")
            coop = self.mode == "coop"
            count = self.settled_count + 1 if coop else len(self.tower) + 1
            expected = min(COOP_WINDOW, count) if coop else count
            if not isinstance(poses, list) or len(poses) != expected or not all(map(valid_pose, poses)):
                return
            if not number(data.get("height"), count * 600):
                return
            if coop:
                origin = data.get("origin_y", 0)
                support = data.get("support", 1)
                if origin not in (self.origin_y, self.origin_y + 32):
                    return
                if type(support) not in (float, int) or not 0 <= support <= 4:
                    return
                self.origin_y = origin
                self.settled_count = count
                if len(self.tower) == COOP_WINDOW:
                    self.tower.pop(0)
            self.tower.append(dict(piece=self.order[0]))
            for body, pose in zip(self.tower, poses):
                body["pose"] = pose
            self.best = max(self.best, int(data["height"]))
            if coop and self.best == ELITE_CM and not self.elite_at:
                self.elite_at = count
            if coop and self.best >= INFINITE_CAP_CM:
                self.pending = False
                self.finish("9,999 m · Tower complete! Team best: %.2f m" % (self.best/100))
                return
        else:
            return
        self.pending = False
        self.advance(p["id"])
        self.revision += 1
        self.order = ["native:" + (infinite_piece(self.best, support, self.tower) if self.mode == "coop" else secrets.choice(CATALOG))]
        self.update(tower=self.tower, order=self.order)

    def leave(self, ws):
        pid = self.players.pop(ws)["id"]
        if not self.players:
            rooms.pop(self.code, None)
            if self.task:
                self.task.cancel()
            return
        if self.phase == "playing":
            if self.mode == "survival" and len(self.alive()) == 1:
                return self.finish("Winner: " + self.alive()[0]["name"])
            if not self.alive():
                return self.rank()
            if self.turn == pid:
                self.turn = self.alive()[0]["id"]
                self.revision += 1
                self.pending = False
                return self.update(tower=self.tower, order=self.order)
        self.update()


def dispatch(ws, d):
    action = d.get("action")
    name = "".join(c for c in str(d.get("name", "")) if c.isalnum() or c in " _")[:18].strip() or "Player"
    room = members.get(ws)
    if action == "score":
        token = str(d.get("token", ""))
        height = d.get("height")
        if len(token) < 24 or not number(height, MAX_SCORE_CM) or height == 0:
            return
        key = hashlib.sha256(token.encode()).hexdigest()
        with db:
            db.execute("INSERT INTO scores VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,height=max(height,excluded.height)", (key,name,int(height)))
        send([ws], "saved", height=height)
    elif action == "scores":
        rows = db.execute("SELECT name,height FROM scores ORDER BY height DESC,name LIMIT 10")
        send([ws], "scores", records=[dict(rank=i,username=n,score=h) for i,(n,h) in enumerate(rows,1)])
    elif action == "leave" and room:
        members.pop(ws).leave(ws)
    elif action == "create" and not room and d.get("mode") in MODES:
        room = Room(d["mode"])
        rooms[room.code] = room
        room.join(ws,name)
    elif action == "join" and not room:
        room = rooms.get(str(d.get("code","")).upper())
        if room:
            room.join(ws,name)
        else:
            send([ws], "error", message="Room code not found.")
    elif room and action == "start":
        room.start(ws)
    elif room and room.phase == "playing" and room.players[ws]["lives"]:
        handler = room.race if room.mode in RACES else room.shared
        handler(room.players[ws], d)


async def handle(ws):
    try:
        async for raw in ws:
            try:
                data = json.loads(raw)
                if isinstance(data,dict):
                    dispatch(ws,data)
            except (ValueError, TypeError, OverflowError, RecursionError):
                send([ws], "error", message="Invalid message.")
    except ConnectionClosed:
        pass
    finally:
        if ws in members:
            members.pop(ws).leave(ws)


async def main():
    global db
    db = sqlite3.connect(os.getenv("STACKEM_DB",str(Path.home()/".stackem_scores.sqlite3")))
    db.execute("CREATE TABLE IF NOT EXISTS scores(id TEXT PRIMARY KEY,name TEXT,height INTEGER)")
    async with serve(handle, os.getenv("STACKEM_BIND","127.0.0.1"), int(os.getenv("STACKEM_PORT","8791")), origins=[None], max_size=1<<20):
        print("Arena ready", flush=True)
        await asyncio.Future()


if __name__ == "__main__":
    asyncio.run(main())
