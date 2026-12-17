"""Exercise the real arena turn/score logic with synthetic bounded tower poses."""
import json
import sqlite3
import sys
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from backend import arena


def check_room(skip, final):
    room = arena.Room("coop")
    room.join("a", "S")
    room.join("b", "A")
    room.start("a")
    recovery = {"native:" + name for name in arena.INFINITE_TIERS[0]["pieces"]}
    assert room.order[0] in recovery | {"native:Cube"}
    for count in range(1, 10002):
        player = room.players["a" if count % 2 else "b"]
        pose = {"origin": [0, 20, 0], "quaternion": [0, 0, 0, 1]}
        room.shared(player, dict(action="drop", revision=count-1, pose=pose))
        assert room.pending
        support = 0.2 if count <= 500 or count % 3 == 0 else 1
        height = count * 100
        if count == 1337 and skip:
            height = 133800
        elif count == 1338 and not skip:
            height = 133700  # Same peak must not trigger the badge twice.
        elif count in (9999, 10000):
            height = 999899
        elif count == 10001:
            height = final
        room.shared(player, dict(action="settled", revision=count-1,
                                 height=height, support=support,
                                 origin_y=(height // 3200)*32,
                                 poses=[pose]*min(40, count)))
        assert room.settled_count == count and room.best == height
        assert (room.elite_at == count) == (count == 1337 and not skip)
        if count < 10001:
            assert room.phase == "playing" and room.revision == count
            assert room.order[0] != room.tower[-1]["piece"]
            if support < 0.48:
                assert room.order[0] in recovery
        assert len(json.dumps(room.tower)) < 16384
    assert room.phase == "finished" and "9,999 m" in room.result
    assert ("%.2f m" % (final / 100)) in room.result
    print("10,001 alternating server turns, skip =", skip, room.result)


def check_scores():
    arena.db = sqlite3.connect(":memory:")
    arena.db.execute("CREATE TABLE scores(id TEXT PRIMARY KEY,name TEXT,height INTEGER)")
    for height in [1900000, 1800000]:
        arena.dispatch("solo", dict(action="score", name="Solo", token="s"*32, height=height))
    assert arena.db.execute("SELECT height FROM scores").fetchone() == (1900000,)
    print("Score above 10,000 m retained")


if __name__ == "__main__":
    with patch.object(arena, "send", lambda *args, **kwargs: None):
        check_room(False, 999900)
        check_room(True, 1000007)
        check_scores()
