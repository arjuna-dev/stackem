# /// script
# dependencies = ["websockets==15.0.1"]
# ///
"""Run against an isolated arena test server, not a shared scoreboard."""
import asyncio
import json
import os
import secrets
from contextlib import AsyncExitStack, asynccontextmanager
import base64
import urllib.request

from websockets.asyncio.client import connect as websocket

URL = os.environ["STACKEM_URL"]
POSE = {"origin": [0,2,0], "quaternion":[0,0,0,1]}


def device_session():
    key = os.getenv("NAKAMA_SERVER_KEY", "stackem-local-server-key")
    auth = base64.b64encode((key + ":").encode()).decode()
    req = urllib.request.Request(URL + "/v2/account/authenticate/device?create=true",
        json.dumps({"id": secrets.token_hex(24)}).encode(),
        {"Authorization": "Basic " + auth, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=5) as response:
        return json.load(response)["token"]


@asynccontextmanager
async def connect(url, **options):
    token = await asyncio.to_thread(device_session)
    async with websocket(url.replace("http", "ws", 1) + "/ws?format=json&token=" + token, **options) as ws:
        yield ws


async def send(ws, action, **fields):
    data = dict(action=action, **fields)
    if action in ("create", "join", "score", "scores"):
        await ws.send(json.dumps({"cid":"1","rpc":{"id":"stackem_arena","payload":json.dumps(dict(data,protocol=2,rules_version=1))}}))
        response = await read(ws, "room" if action in ("create","join") else ("saved" if action=="score" else "scores"))
        if action in ("score","scores"):
            return response
        ws.room_id = response["match_id"]
        await ws.send(json.dumps({"cid":"2","match_join":{"match_id":ws.room_id,"metadata":{"name":fields["name"]}}}))
        return
    payload = base64.b64encode(json.dumps(data).encode()).decode()
    await ws.send(json.dumps({"match_data_send":{"match_id":ws.room_id,"op_code":1,"data":payload,"reliable":True}}))


async def read(ws, event="state", **fields):
    async with asyncio.timeout(130 if fields.get("phase") == "finished" else 5):
        while True:
            envelope = json.loads(await ws.recv())
            assert "error" not in envelope, envelope
            if "rpc" in envelope:
                msg = json.loads(envelope["rpc"]["payload"])
            elif "match_data" in envelope:
                msg = json.loads(base64.b64decode(envelope["match_data"]["data"]))
            else:
                continue
            assert msg.get("event") != "error", msg
            if msg.get("event") == event and all(msg.get(k) == v for k,v in fields.items()):
                return msg


async def begin(group, mode):
    host = group[0]
    await send(host,"create",mode=mode,name="P0")
    joined = await read(host,"joined")
    for i,ws in enumerate(group[1:],1):
        await send(ws,"join",code=joined["code"],name=f"P{i}")
        await read(ws,"joined")
    for ws in group:
        await send(ws,"ready",ready=True)
    await read(host,can_start=True)
    await send(host,"start")
    states = [await read(ws,start=True) for ws in group]
    assert all(s["order"] == states[0]["order"] for s in states)
    assert len(states[0]["players"]) == len(group)
    return states[0]


async def match(mode, size):
    async with AsyncExitStack() as stack:
        group = [await stack.enter_async_context(connect(URL, max_queue=None)) for _ in range(size)]
        state = await begin(group,mode)
        host = group[0]
        await send(host, "drop", revision=0, pose=POSE)
        await read(host, drop=POSE)
        await send(host,"settled",revision=0,poses=[POSE],height=150)
        await read(host, revision=1)
        await send(group[1],"drop",revision=1,pose=POSE)
        await read(group[1],drop=POSE)
        await send(group[1],"lost",revision=1)
        result = await read(host,phase="finished")
        assert "1.50 m" in result["result"]
        print("PASS",mode,size,flush=True)


async def scores():
    async with connect(URL) as ws:
        for height in [1900000, 1800000]:
            saved = await send(ws,"score",name="Solo",height=height)
            assert saved["height"] == height
        result = await send(ws,"scores")
        assert any(row["username"] == "Solo" and int(row["score"]) == 1900000 for row in result["records"]), result
        print("PASS Nakama score retention",flush=True)


async def main():
    await scores()
    # Competitive protocols and real deadlines are covered by test_arena.mjs.
    await asyncio.gather(match("coop",2), match("coop",4))


if __name__ == "__main__":
    asyncio.run(main())
