# /// script
# dependencies = ["websockets==15.0.1"]
# ///
"""Run against an isolated arena test server, not a shared scoreboard."""
import asyncio
import json
import os
import secrets
import time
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
        await ws.send(json.dumps({"cid":"1","rpc":{"id":"stackem_arena","payload":json.dumps(data)}}))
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
    await send(host,"start")
    states = [await read(ws,start=True) for ws in group]
    assert all(s["order"] == states[0]["order"] for s in states)
    assert len(states[0]["players"]) == len(group)
    return states[0]


async def match(mode, size):
    async with AsyncExitStack() as stack:
        group = [await stack.enter_async_context(connect(URL, max_queue=None)) for _ in range(size)]
        state = await begin(group,mode)
        start = time.monotonic()
        if mode in ("height","pieces"):
            assert state["seconds"] == 120 and len(state["order"]) == 20
            for count in range(1,21):
                await send(group[0],"settled",count=count,height=100*count,attempt=0)
            if mode == "pieces":
                result = await read(group[-1],phase="finished")
                assert "P0 stacked all 20" in result["result"]
            else:
                await send(group[0],"settled",count=21,height=3000,attempt=0)
                for count in range(1,11):
                    await send(group[1],"settled",count=count,height=250*count,attempt=0)
                await send(group[1],"lost",attempt=0)
                for attempt in range(3):
                    await send(group[2],"lost",attempt=attempt)
                result = await read(group[0],phase="finished")
                assert 119 <= time.monotonic()-start <= 126
                assert result["players"][0]["current"] == 21 and result["players"][0]["attempt"] == 0
                assert result["result"] == "Winner: P0" and result["players"][2]["lives"] == 0, result
        else:
            for revision in range(20):
                i = next(i for i,p in enumerate(state["players"]) if p["id"]==state["turn"])
                ws = group[i]
                await send(ws,"drop",revision=revision,pose=POSE)
                await read(ws,drop=POSE,revision=revision)
                if (mode == "coop" and revision == 0) or (mode == "survival" and i == 1):
                    await send(ws,"settled",revision=revision,poses=[POSE],height=150)
                else:
                    await send(ws,"lost",revision=revision)
                state = await read(ws)
                if state["phase"]=="finished":
                    break
                assert state["revision"] == revision + 1
            assert state["phase"]=="finished"
            if mode=="coop":
                assert "1.50 m" in state["result"]
            else:
                assert state["result"]=="Winner: P1"
                assert sum(p["lives"] > 0 for p in state["players"])==1
        print("PASS",mode,size,flush=True)


async def deadline():
    async with connect(URL, max_queue=None) as a, connect(URL, max_queue=None) as b:
        await begin([a,b],"pieces")
        for count in range(1,4):
            await send(a,"settled",count=count,height=count*80,attempt=0)
        await send(a,"lost",attempt=0)
        await send(b,"settled",count=1,height=400,attempt=0)
        assert (await read(a,phase="finished"))["result"]=="Winner: P0"
        print("PASS peak piece count after collapse",flush=True)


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
    await asyncio.gather(deadline(), match("height",4), match("pieces",2),
                         match("coop",1), match("coop",4), match("survival",4))


if __name__ == "__main__":
    asyncio.run(main())
