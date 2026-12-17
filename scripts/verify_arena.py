# /// script
# dependencies = ["websockets==15.0.1"]
# ///
"""Run against an isolated arena test server, not a shared scoreboard."""
import asyncio
import json
import os
import secrets
import time
from contextlib import AsyncExitStack

from websockets.asyncio.client import connect

URL = os.environ["STACKEM_URL"]
POSE = {"origin": [0,2,0], "quaternion":[0,0,0,1]}


async def send(ws, action, **fields):
    await ws.send(json.dumps(dict(action=action, **fields)))


async def read(ws, event="state", **fields):
    async with asyncio.timeout(130 if fields.get("phase") == "finished" else 5):
        while True:
            msg = json.loads(await ws.recv())
            if msg["event"] == event and all(msg.get(k) == v for k,v in fields.items()):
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


async def main():
    await asyncio.gather(deadline(), match("height",4), match("pieces",2),
                         match("coop",1), match("coop",4), match("survival",4))


if __name__ == "__main__":
    asyncio.run(main())
